/*
 * Copyright (C) 2026 Renesas Electronics Corporation.
 *
 * SPDX-License-Identifier: MIT
 */

/*
 * MPU demo of the FreeRTOS RH850 port (MPU wrapper V2).
 *
 * The demo runs on PE0 only (configNUMBER_OF_CORES = 1) or on PE0 to PEn (configNUMBER_OF_CORES > 1).
 * Tests of the demo:
 *
 * - The RW task (unprivileged) has read/write access to ulSharedMemory and writes to ulSharedMemory.
 *
 * - The RO task (unprivileged) has read-only access to ulSharedMemory. The RO task reads ulSharedMemory, then
 *   writes to ulSharedMemory. The write must raise an MDP exception. The fault handler recognizes the expected
 *   fault, skips the faulting instruction and the task continues. An unexpected fault halts in the fault entry.
 *   In addition, the RO task checks the protection of the kernel by the port:
 *   - A read and a write of the privileged RAM (kernel data) must raise an MDP exception.
 *   - A call of a function of the privileged flash (kernel code) must raise an MIP exception.
 *   - The system calls of the MPU wrappers (xTaskGetTickCount, vTaskDelay) must work.
 *
 * - The Abnormal task (unprivileged) makes accesses rejected by the MPU, and the fault handler records the MPU
 *   exception registers (FEIC, FEPC, MEA, MEI) of each access:
 *   - Byte, half-word and word writes to the read-only memory of the task (MDP, MEA is the address of the access).
 *   - A call of code placed in a non-executable data region (MIP, FEPC is the address of the data).
 *   - A read of a peripheral register, which no MPU region grants to User mode (MDP).
 *
 * - The check task (privileged) verifies the results once a second, prints "MPU demo: PASS" or "MPU demo: FAIL"
 *   with configPRINTF() and sets pcMPUDemoStatus (debugger watch window). The check task prints the recorded
 *   registers of the Abnormal task once.
 *
 * With configNUMBER_OF_CORES > 1 (SMP):
 * - The RO task is pinned to mpuRO_CORE, the Abnormal task to mpuABNORMAL_CORE and the check task to PE0.
 *
 * - The RW task also writes to the privileged RAM in each loop, which must raise an MDP exception. The check task
 *   moves the RW task to the next PE once a second with vTaskCoreAffinitySet(): the MPU settings of the task are
 *   then applied on every PE. The fault handler counts the faults of the RW task per PE.
 *
 * - The MPU of each PE is local: the port configures the MPU regions of FreeRTOS on each PE when the first task
 *   starts on the PE (vPortSetupMPU). The fault entry of the startup code uses one fault stack per PE, and the
 *   fault handler identifies the faulting task with the current task of the faulting PE.
 */

#include <stdint.h>

/* FreeRTOS includes. */
#include "FreeRTOS.h"
#include "task.h"

/* Demo includes. */
#include "mpu_demo.h"

#define mpuSTACK_DEPTH                ( 256U )
#define mpuSHARED_MEMORY_WORDS        ( 8U )
#define mpuDATA_CODE_WORDS            ( 8U )
#define mpuPROBE_MARKER               ( 0x5A5A5A5AUL )
#define mpuPRIVILEGED_CANARY          ( 0xC0FFEE00UL )

/* Priorities of the tasks: the check task runs above the unprivileged tasks. */
#define mpuUSER_TASK_PRIORITY         ( tskIDLE_PRIORITY + 1U )
#define mpuCHECK_TASK_PRIORITY        ( tskIDLE_PRIORITY + 2U )

/* Periods of the task loops in milliseconds. */
#define mpuRW_TASK_PERIOD_MS          ( 10U )
#define mpuRO_TASK_PERIOD_MS          ( 100U )
#define mpuABNORMAL_TASK_PERIOD_MS    ( 100U )
#define mpuCHECK_TASK_PERIOD_MS       ( 1000U )

#if ( configNUMBER_OF_CORES > 1 )
    /* PE of each pinned task. The RW task starts on mpuRW_FIRST_CORE and moves over every PE. */
    #define mpuRO_CORE          ( ( configNUMBER_OF_CORES > 2 ) ? 1 : 0 )
    #define mpuABNORMAL_CORE    ( configNUMBER_OF_CORES - 1 )
    #define mpuCHECK_CORE       ( 0 )
    #define mpuRW_FIRST_CORE    ( 0 )

/* Affinity mask that pins a task to the PE core. */
    #define mpuCORE_AFFINITY( core )    ( ( UBaseType_t ) 1U << ( core ) )
#endif

/*
 * Exception codes of FEIC for an MPU violation: the lower half-word of FEIC holds the exception code.
 * Depending on the device, the CPU reports 90H (MIP) and 91H (MDP), or 98H (MIP) and 99H (MDP).
 * The demo handles 98H and 99H as 90H and 91H.
 */
#define mpuFEIC_CODE_MASK    ( 0x0000FFFFUL )
#define mpuFEIC_MIP          ( 0x90UL )
#define mpuFEIC_MDP          ( 0x91UL )
#define mpuFEIC_HV_MIP       ( 0x98UL )
#define mpuFEIC_HV_MDP       ( 0x99UL )

/* FEIC with 98H and 99H replaced by 90H and 91H. The upper half-word of FEIC does not change. */
#define mpuFEIC_NORMALIZE( x )                                \
    ( ( ( ( x ) & mpuFEIC_CODE_MASK ) == mpuFEIC_HV_MIP ) ?   \
      ( ( ( x ) & ~mpuFEIC_CODE_MASK ) | mpuFEIC_MIP ) :      \
      ( ( ( ( x ) & mpuFEIC_CODE_MASK ) == mpuFEIC_HV_MDP ) ? \
        ( ( ( x ) & ~mpuFEIC_CODE_MASK ) | mpuFEIC_MDP ) : ( x ) ) )

/* Violation detail bits of FEIC: violation of a read, write or execution in User mode. */
#define mpuFEIC_UR                  ( 1UL << 16UL )
#define mpuFEIC_UW                  ( 1UL << 17UL )
#define mpuFEIC_UX                  ( 1UL << 18UL )
#define mpuFEIC_USER_READ_MDP       ( mpuFEIC_UR | mpuFEIC_MDP )
#define mpuFEIC_USER_WRITE_MDP      ( mpuFEIC_UW | mpuFEIC_MDP )
#define mpuFEIC_USER_EXECUTE_MIP    ( mpuFEIC_UX | mpuFEIC_MIP )

/* MPU violation information register MEI (regID 8, selID 2). */
#define mpuMEI_REGISTER_ID          ( 8 )
#define mpuMEI_REGISTER_SEL         ( 2 )

/* Bit position and mask of each MEI field. */
#define mpuMEI_LEN_SHIFT            ( 28U )
#define mpuMEI_LEN_MASK             ( 0xFU )
#define mpuMEI_REG_SHIFT            ( 16U )
#define mpuMEI_REG_MASK             ( 0x1FU )
#define mpuMEI_DS_SHIFT             ( 9U )
#define mpuMEI_DS_MASK              ( 0x7U )
#define mpuMEI_U_SHIFT              ( 8U )
#define mpuMEI_U_MASK               ( 0x1U )
#define mpuMEI_ITYPE_SHIFT          ( 1U )
#define mpuMEI_ITYPE_MASK           ( 0x1FU )
#define mpuMEI_RW_SHIFT             ( 0U )
#define mpuMEI_RW_MASK              ( 0x1U )

/* MEI value with the fields len, reg, ds, u, itype and rw. */
#define mpuMEI( len, reg, ds, u, itype, rw )                                                              \
    ( ( ( len ) << mpuMEI_LEN_SHIFT ) | ( ( reg ) << mpuMEI_REG_SHIFT ) | ( ( ds ) << mpuMEI_DS_SHIFT ) | \
      ( ( u ) << mpuMEI_U_SHIFT ) | ( ( itype ) << mpuMEI_ITYPE_SHIFT ) | ( ( rw ) << mpuMEI_RW_SHIFT ) )

/* Values of the MEI fields for the accesses of mpu_probes. */
#define mpuMEI_LEN_32_BIT            ( 4U )  /* ld.w, st.b, st.h and st.w (disp16) are 32-bit instructions. */
#define mpuMEI_ITYPE_LD_ST_DISP16    ( 1U )  /* Load or store instruction with a 16-bit displacement. */
#define mpuMEI_REG_PROBE_DATA        ( 7U )  /* r7: data register of the store probes. */
#define mpuMEI_REG_PROBE_RESULT      ( 10U ) /* r10: result register of the load probe. */
#define mpuMEI_DS_BYTE               ( 0U )
#define mpuMEI_DS_HALFWORD           ( 1U )
#define mpuMEI_DS_WORD               ( 2U )
#define mpuMEI_U_SIGNED              ( 0U )
#define mpuMEI_RW_READ               ( 0U )
#define mpuMEI_RW_WRITE              ( 1U )

/* MEI of a store probe with the data size ds, and MEI of the load probe. */
#define mpuMEI_PROBE_STORE( ds ) \
    mpuMEI( mpuMEI_LEN_32_BIT, mpuMEI_REG_PROBE_DATA, ( ds ), mpuMEI_U_SIGNED, mpuMEI_ITYPE_LD_ST_DISP16, mpuMEI_RW_WRITE )
#define mpuMEI_PROBE_LOAD_WORD \
    mpuMEI( mpuMEI_LEN_32_BIT, mpuMEI_REG_PROBE_RESULT, mpuMEI_DS_WORD, mpuMEI_U_SIGNED, mpuMEI_ITYPE_LD_ST_DISP16, mpuMEI_RW_READ )

/* Size in bytes of the probe instructions: ld.w, st.b, st.h and st.w with a 16-bit displacement. */
#define mpuPROBE_INSTRUCTION_SIZE     ( 4U )

/* Faults expected by the RO task (and mpuTEST_WRITE_PRIVILEGED by the RW task with SMP). */
#define mpuTEST_NONE                  ( 0U )
#define mpuTEST_WRITE_READ_ONLY       ( 1U ) /* Write to ulSharedMemory (read-only for the RO task). */
#define mpuTEST_READ_PRIVILEGED       ( 2U ) /* Read of the privileged RAM. */
#define mpuTEST_WRITE_PRIVILEGED      ( 3U ) /* Write to the privileged RAM. */
#define mpuTEST_EXECUTE_PRIVILEGED    ( 4U ) /* Call of a function of the privileged flash. */
#define mpuNUM_TESTS                  ( 5U )

/* Faults expected by the Abnormal task. */
#define mpuABN_WRITE_BYTE             ( 1U ) /* st.b to ulSharedMemory + 1 (read-only). */
#define mpuABN_WRITE_HALF_WORD        ( 2U ) /* st.h to ulSharedMemory + 2 (read-only). */
#define mpuABN_WRITE_WORD             ( 3U ) /* st.w to ulSharedMemory + 4 (read-only). */
#define mpuABN_EXECUTE_DATA           ( 4U ) /* Call of ulDataCode (read/write, execute never). */
#define mpuABN_READ_PERIPHERAL        ( 5U ) /* ld.w from the MSR_OSTM register (no region). */
#define mpuNUM_ABN_TESTS              ( 6U )

/* Byte offsets in ulSharedMemory of the byte, half-word and word writes of the Abnormal task. */
#define mpuABN_BYTE_OFFSET            ( 1U )
#define mpuABN_HALF_WORD_OFFSET       ( 2U )
#define mpuABN_WORD_OFFSET            ( 4U )

/* Address of the byte at a byte offset in ulSharedMemory. */
#define mpuSHARED_ADDRESS( offset )    ( ( uint32_t ) ulSharedMemory + ( offset ) )

/* Registers recorded for each fault of the Abnormal task. */
#define mpuREG_FEIC             ( 0U )
#define mpuREG_FEPC             ( 1U )
#define mpuREG_MEA              ( 2U )
#define mpuREG_MEI              ( 3U )
#define mpuNUM_REGS             ( 4U )

/*
 * Size in words of the fault stack of each PE. The fault entry of the startup code (mpuFAULT_STACK_SIZE) uses the
 * same size in bytes: keep both values the same.
 */
#define mpuFAULT_STACK_WORDS    ( 128U )

/* Machine code of "jmp [lp]" (0x007F), twice per word, placed in a data region by the execute test. */
#define mpuJMP_LP_OPCODES       ( 0x007F007FUL )

/* MSR_OSTM, the module standby register of OSTM: a peripheral register for the read test of the Abnormal task. */
#define mpuMSR_OSTM_ADDRESS     ( 0xFF981180UL )

/* Status of the RO task, in a read/write memory region of the RO task. */
typedef struct MPUDemoStatus
{
    volatile uint32_t ulExpectedFault;          /* Test of the next access of the RO task. */
    volatile uint32_t ulFaults[ mpuNUM_TESTS ]; /* Expected faults handled by ulMPUFaultHandler(), per test. */
    volatile uint32_t ulTickCount;              /* Last value of xTaskGetTickCount() (MPU wrapper system call). */
    volatile uint32_t ulLoops;                  /* Completed test loops. */
    volatile uint32_t ulErrors;                 /* Unexpected results seen by the RO task. */
} MPUDemoStatus_t;

/* Status of the Abnormal task, in a read/write memory region of the Abnormal task. */
typedef struct MPUAbnormalStatus
{
    volatile uint32_t ulExpectedFault;                                /* Test of the next access. */
    volatile uint32_t ulFaults[ mpuNUM_ABN_TESTS ];                   /* Expected faults handled, per test. */
    volatile uint32_t ulRegisters[ mpuNUM_ABN_TESTS ][ mpuNUM_REGS ]; /* FEIC, FEPC, MEA, MEI of the last fault. */
    volatile uint32_t ulLoops;                                        /* Completed test loops. */
    volatile uint32_t ulErrors;                                       /* Unexpected results seen by the task. */
} MPUAbnormalStatus_t;

#if ( configNUMBER_OF_CORES > 1 )
    /* Status of the RW task, in a read/write memory region of the RW task. */
    typedef struct MPURWStatus
    {
        volatile uint32_t ulExpectedFault;                          /* Test of the next access. */
        volatile uint32_t ulFaultsPerCore[ configNUMBER_OF_CORES ]; /* Expected faults handled, per PE. */
        volatile uint32_t ulLoops;                                  /* Completed loops. */
        volatile uint32_t ulErrors;                                 /* Unexpected results seen by the task. */
    } MPURWStatus_t;
#endif

typedef void (* DataCode_t)( void );

/* Memory access probes of the demo (assembler file mpu_probes). */
extern void vMPUProbeWrite( volatile uint32_t * pulAddress,
                            uint32_t ulValue );
extern void vMPUProbeWriteByte( volatile uint8_t * pucAddress,
                                uint32_t ulValue );
extern void vMPUProbeWriteHalfWord( volatile uint16_t * pusAddress,
                                    uint32_t ulValue );
extern uint32_t ulMPUProbeRead( const volatile uint32_t * pulAddress );
extern void vMPUProbePrivilegedFunction( void );
extern void vMPUProbeWriteInstruction( void );
extern void vMPUProbeWriteByteInstruction( void );
extern void vMPUProbeWriteHalfWordInstruction( void );
extern void ulMPUProbeReadInstruction( void );

/*
 * Memory shared by the unprivileged tasks: read/write for the RW task, read-only for the RO and Abnormal tasks.
 * The MPU regions of the tasks need 4-byte aligned addresses and sizes (portMPU_ADDRESS_ALIGNMENT).
 */
static volatile uint32_t ulSharedMemory[ mpuSHARED_MEMORY_WORDS ];

/*
 * "Code" in a data region of the Abnormal task: read/write, execute never.
 * The Abnormal task calls ulDataCode, and the call must raise an MIP exception.
 * vStartMPUDemo() fills ulDataCode with "jmp [lp]" instructions: if the MPU does not stop the call, "jmp [lp]"
 * returns to the caller and the Abnormal task records an error.
 */
static volatile uint32_t ulDataCode[ mpuDATA_CODE_WORDS ];

/* Status of the unprivileged tasks. */
static MPUDemoStatus_t xROTaskStatus;
static MPUAbnormalStatus_t xAbnormalStatus;

#if ( configNUMBER_OF_CORES > 1 )
    static MPURWStatus_t xRWTaskStatus;
#endif

/* Result of the last check of the check task, for a debugger watch window: "Running", "PASS" or "FAIL". */
const char * volatile pcMPUDemoStatus = "Running";

/* Number of checks of the check task. */
volatile uint32_t ulMPUDemoChecks = 0U;

#if defined( __ghs__ )

/*
 * The first PRIVILEGED_DATA variable of a file sets the storage type of the privileged_data section in the file.
 * ulPrivilegedDataAnchor has an initial value and comes before the other PRIVILEGED_DATA variables of mpu_demo.c:
 * every PRIVILEGED_DATA variable of mpu_demo.c stays in the privileged_data section, as described in
 * FreeRTOSConfig.h. The demo does not use the value of ulPrivilegedDataAnchor.
 */
    PRIVILEGED_DATA static volatile uint32_t ulPrivilegedDataAnchor __attribute__( ( used ) ) = 1UL;
#endif

/* Kernel data of the demo. The unprivileged tasks have no access to the privileged RAM. */
PRIVILEGED_DATA static volatile uint32_t ulPrivilegedCanary;

/* Fault stacks of the MPU fault entry of the startup code, one per PE. */
#if defined( __ICCRH850__ )
    /* The fault entry keeps the stack pointer 8-byte aligned, as the stacks of the startup code. */
    #pragma data_alignment = 8
#endif
PRIVILEGED_DATA uint32_t ulMPUFaultStack[ configNUMBER_OF_CORES ][ mpuFAULT_STACK_WORDS ];

/* Expected faults handled per PE. */
PRIVILEGED_DATA volatile uint32_t ulMPUFaultsPerCore[ configNUMBER_OF_CORES ];

/* Registers and PE of the last unexpected MPU fault. The fault entry halts in _vMPUFaultEntry_Halt. */
PRIVILEGED_DATA volatile uint32_t ulMPUUnexpectedFaultFEPC;
PRIVILEGED_DATA volatile uint32_t ulMPUUnexpectedFaultFEIC;
PRIVILEGED_DATA volatile uint32_t ulMPUUnexpectedFaultMEA;
PRIVILEGED_DATA volatile uint32_t ulMPUUnexpectedFaultMEI;
PRIVILEGED_DATA volatile uint32_t ulMPUUnexpectedFaultCore;

/*
 * Stacks and task buffers of the unprivileged tasks. The TCB of a statically created task is the task buffer: the
 * address of the buffer is the kernel handle of the task.
 */
static StackType_t xRWAccessTaskStack[ mpuSTACK_DEPTH ];
static StackType_t xROAccessTaskStack[ mpuSTACK_DEPTH ];
static StackType_t xAbnormalTaskStack[ mpuSTACK_DEPTH ];
static StaticTask_t xRWAccessTaskBuffer;
static StaticTask_t xROAccessTaskBuffer;
static StaticTask_t xAbnormalTaskBuffer;

static void prvRWAccessTask( void * pvParameters );
static void prvROAccessTask( void * pvParameters );
static void prvAbnormalTask( void * pvParameters );
static void prvCheckTask( void * pvParameters );
static BaseType_t prvCheckAbnormalRegisters( BaseType_t xPrint );
static uint32_t prvResumeROTaskFault( uint32_t ulTest,
                                      uint32_t ulCode,
                                      uint32_t ulFEPC,
                                      uint32_t ulMEA,
                                      uint32_t ulLP ) PRIVILEGED_FUNCTION;
static uint32_t prvResumeAbnormalTaskFault( uint32_t ulTest,
                                            uint32_t ulCode,
                                            uint32_t ulFEPC,
                                            uint32_t ulMEA,
                                            uint32_t ulLP ) PRIVILEGED_FUNCTION;
uint32_t ulMPUFaultHandler( uint32_t ulFEPC,
                            uint32_t ulFEIC,
                            uint32_t ulMEA,
                            uint32_t ulLP ) PRIVILEGED_FUNCTION;

/*-----------------------------------------------------------*/

static void prvRWAccessTask( void * pvParameters )
{
    uint32_t ulValue = 0U;

    ( void ) pvParameters;

    for( ; ; )
    {
        /* The RW task has read/write access to ulSharedMemory: the write succeeds. */
        ulValue++;
        ulSharedMemory[ 0 ] = ulValue;

        #if ( configNUMBER_OF_CORES > 1 )
        {
            /*
             * A write to the privileged RAM must raise an MDP exception on the current PE of the task.
             * The fault handler counts the fault for the PE and clears ulExpectedFault.
             */
            xRWTaskStatus.ulExpectedFault = mpuTEST_WRITE_PRIVILEGED;
            vMPUProbeWrite( &ulPrivilegedCanary, 0U );

            if( xRWTaskStatus.ulExpectedFault != mpuTEST_NONE )
            {
                xRWTaskStatus.ulErrors++;
            }

            xRWTaskStatus.ulLoops++;
        }
        #endif /* configNUMBER_OF_CORES > 1 */

        vTaskDelay( pdMS_TO_TICKS( mpuRW_TASK_PERIOD_MS ) );
    }
}

/*-----------------------------------------------------------*/

static void prvROAccessTask( void * pvParameters )
{
    uint32_t ulValue;

    ( void ) pvParameters;

    for( ; ; )
    {
        /*
         * 1. Read the shared memory. The RO task has read-only access to the shared memory: the read succeeds.
         *
         * 2. Set ulExpectedFault, then write to the shared memory. The write raises an MDP exception.
         *    ulExpectedFault tells the fault handler about the expected fault. The handler resumes at the next
         *    instruction and clears ulExpectedFault.
         *
         * 3. Check the exception: the handler has cleared ulExpectedFault.
         */
        ulValue = ulSharedMemory[ 0 ];
        ( void ) ulValue;

        xROTaskStatus.ulExpectedFault = mpuTEST_WRITE_READ_ONLY;
        vMPUProbeWrite( &( ulSharedMemory[ 0 ] ), 0U );

        if( xROTaskStatus.ulExpectedFault != mpuTEST_NONE )
        {
            xROTaskStatus.ulErrors++;
        }

        /* The same sequence for a read of the privileged RAM. The blocked read returns mpuPROBE_MARKER. */
        xROTaskStatus.ulExpectedFault = mpuTEST_READ_PRIVILEGED;
        ulValue = ulMPUProbeRead( &ulPrivilegedCanary );

        if( ( xROTaskStatus.ulExpectedFault != mpuTEST_NONE ) || ( ulValue != mpuPROBE_MARKER ) )
        {
            xROTaskStatus.ulErrors++;
        }

        /* The same sequence for a write to the privileged RAM. The check task verifies ulPrivilegedCanary. */
        xROTaskStatus.ulExpectedFault = mpuTEST_WRITE_PRIVILEGED;
        vMPUProbeWrite( &ulPrivilegedCanary, 0U );

        if( xROTaskStatus.ulExpectedFault != mpuTEST_NONE )
        {
            xROTaskStatus.ulErrors++;
        }

        /* The same sequence for a call of a function of the privileged flash. The handler returns to the caller. */
        xROTaskStatus.ulExpectedFault = mpuTEST_EXECUTE_PRIVILEGED;
        vMPUProbePrivilegedFunction();

        if( xROTaskStatus.ulExpectedFault != mpuTEST_NONE )
        {
            xROTaskStatus.ulErrors++;
        }

        /* The system calls of the MPU wrappers work. */
        xROTaskStatus.ulTickCount = ( uint32_t ) xTaskGetTickCount();
        xROTaskStatus.ulLoops++;

        vTaskDelay( pdMS_TO_TICKS( mpuRO_TASK_PERIOD_MS ) );
    }
}

/*-----------------------------------------------------------*/

static void prvAbnormalTask( void * pvParameters )
{
    uint32_t ulValue;

    /*
     * Function pointer to the data "code". volatile: without volatile, a compiler can call the constant address with
     * "jarl disp22", which cannot reach the RAM from the flash. The call must be "jarl [reg]".
     */
    DataCode_t volatile pxDataCode = ( DataCode_t ) ( uintptr_t ) ulDataCode;

    ( void ) pvParameters;

    for( ; ; )
    {
        /* Byte, half-word and word writes to the read-only memory, at different offsets. */
        xAbnormalStatus.ulExpectedFault = mpuABN_WRITE_BYTE;
        vMPUProbeWriteByte( ( volatile uint8_t * ) mpuSHARED_ADDRESS( mpuABN_BYTE_OFFSET ), 0U );

        if( xAbnormalStatus.ulExpectedFault != mpuTEST_NONE )
        {
            xAbnormalStatus.ulErrors++;
        }

        xAbnormalStatus.ulExpectedFault = mpuABN_WRITE_HALF_WORD;
        vMPUProbeWriteHalfWord( ( volatile uint16_t * ) mpuSHARED_ADDRESS( mpuABN_HALF_WORD_OFFSET ), 0U );

        if( xAbnormalStatus.ulExpectedFault != mpuTEST_NONE )
        {
            xAbnormalStatus.ulErrors++;
        }

        xAbnormalStatus.ulExpectedFault = mpuABN_WRITE_WORD;
        vMPUProbeWrite( ( volatile uint32_t * ) mpuSHARED_ADDRESS( mpuABN_WORD_OFFSET ), 0U );

        if( xAbnormalStatus.ulExpectedFault != mpuTEST_NONE )
        {
            xAbnormalStatus.ulErrors++;
        }

        /* A call of code in a non-executable data region must raise an MIP exception. */
        xAbnormalStatus.ulExpectedFault = mpuABN_EXECUTE_DATA;
        pxDataCode();

        if( xAbnormalStatus.ulExpectedFault != mpuTEST_NONE )
        {
            xAbnormalStatus.ulErrors++;
        }

        /* A read of a peripheral register from User mode must raise an MDP exception. */
        xAbnormalStatus.ulExpectedFault = mpuABN_READ_PERIPHERAL;
        ulValue = ulMPUProbeRead( ( const volatile uint32_t * ) mpuMSR_OSTM_ADDRESS );

        if( ( xAbnormalStatus.ulExpectedFault != mpuTEST_NONE ) || ( ulValue != mpuPROBE_MARKER ) )
        {
            xAbnormalStatus.ulErrors++;
        }

        xAbnormalStatus.ulLoops++;

        vTaskDelay( pdMS_TO_TICKS( mpuABNORMAL_TASK_PERIOD_MS ) );
    }
}

/*-----------------------------------------------------------*/

/*
 * Check the MPU exception registers recorded for each test of the Abnormal task, as described in the
 * RH850/U2A, U2B and U2C Group User's Manuals: Hardware:
 * - FEIC: bits 15-0 hold the exception code (MIP 90H, MDP 91H), bits 18-16 the violation in User mode
 *   (UX, UW, UR).
 *
 * - MEA: the access address of a data protection violation (MDP), or the PC of the instruction of an
 *   execution protection violation (MIP).
 *
 * - MEI: updated only for a data protection violation: LEN (code size), REG (source or destination register),
 *   DS (data size), U (sign extension), ITYPE (instruction type), RW (read/write).
 *
 * Return pdTRUE when all registers have the expected values, and print the decoded registers when xPrint is pdTRUE.
 */
static BaseType_t prvCheckAbnormalRegisters( BaseType_t xPrint )
{
    static const char * const pcNames[ mpuNUM_ABN_TESTS ] =
    {
        "",
        "st.b r7 to read-only   ",
        "st.h r7 to read-only   ",
        "st.w r7 to read-only   ",
        "execute data region    ",
        "ld.w r10 from peripheral"
    };
    uint32_t const ulExpected[ mpuNUM_ABN_TESTS ][ mpuNUM_REGS ] =
    {
        /* FEIC                     FEPC                                            MEA                                           MEI */
        { 0U,                       0U,                                             0U,                                           0U                                       },
        { mpuFEIC_USER_WRITE_MDP,   ( uint32_t ) vMPUProbeWriteByteInstruction,     mpuSHARED_ADDRESS( mpuABN_BYTE_OFFSET ),      mpuMEI_PROBE_STORE( mpuMEI_DS_BYTE )     },
        { mpuFEIC_USER_WRITE_MDP,   ( uint32_t ) vMPUProbeWriteHalfWordInstruction, mpuSHARED_ADDRESS( mpuABN_HALF_WORD_OFFSET ), mpuMEI_PROBE_STORE( mpuMEI_DS_HALFWORD ) },
        { mpuFEIC_USER_WRITE_MDP,   ( uint32_t ) vMPUProbeWriteInstruction,         mpuSHARED_ADDRESS( mpuABN_WORD_OFFSET ),      mpuMEI_PROBE_STORE( mpuMEI_DS_WORD )     },
        { mpuFEIC_USER_EXECUTE_MIP, ( uint32_t ) ulDataCode,                        ( uint32_t ) ulDataCode,                      0U /* Not updated by MIP. */             },
        { mpuFEIC_USER_READ_MDP,    ( uint32_t ) ulMPUProbeReadInstruction,         mpuMSR_OSTM_ADDRESS,                          mpuMEI_PROBE_LOAD_WORD                   }
    };
    BaseType_t xPass = pdTRUE;
    BaseType_t xTestPass;
    uint32_t ulTest;
    uint32_t ulMEI;

    for( ulTest = mpuABN_WRITE_BYTE; ulTest < mpuNUM_ABN_TESTS; ulTest++ )
    {
        volatile uint32_t const * const pulRegs = xAbnormalStatus.ulRegisters[ ulTest ];

        ulMEI = pulRegs[ mpuREG_MEI ];
        xTestPass = ( ( mpuFEIC_NORMALIZE( pulRegs[ mpuREG_FEIC ] ) == ulExpected[ ulTest ][ mpuREG_FEIC ] ) &&
                      ( pulRegs[ mpuREG_FEPC ] == ulExpected[ ulTest ][ mpuREG_FEPC ] ) &&
                      ( pulRegs[ mpuREG_MEA ] == ulExpected[ ulTest ][ mpuREG_MEA ] ) &&
                      ( ( ulTest == mpuABN_EXECUTE_DATA ) || ( ulMEI == ulExpected[ ulTest ][ mpuREG_MEI ] ) ) ) ? pdTRUE : pdFALSE;

        if( xTestPass == pdFALSE )
        {
            xPass = pdFALSE;
        }

        if( xPrint == pdTRUE )
        {
            configPRINTF( ( "MPU abnormal %u %s: FEIC %08x (code %03x U%s%s%s) FEPC %08x MEA %08x",
                            ( unsigned ) ulTest,
                            pcNames[ ulTest ],
                            ( unsigned ) pulRegs[ mpuREG_FEIC ],
                            ( unsigned ) ( pulRegs[ mpuREG_FEIC ] & mpuFEIC_CODE_MASK ),
                            ( ( pulRegs[ mpuREG_FEIC ] & mpuFEIC_UR ) != 0U ) ? "R" : "",
                            ( ( pulRegs[ mpuREG_FEIC ] & mpuFEIC_UW ) != 0U ) ? "W" : "",
                            ( ( pulRegs[ mpuREG_FEIC ] & mpuFEIC_UX ) != 0U ) ? "X" : "",
                            ( unsigned ) pulRegs[ mpuREG_FEPC ],
                            ( unsigned ) pulRegs[ mpuREG_MEA ] ) );

            if( ulTest == mpuABN_EXECUTE_DATA )
            {
                configPRINTF( ( " MEI not updated by MIP %s\r\n", ( xTestPass == pdTRUE ) ? "OK" : "NG" ) );
            }
            else
            {
                configPRINTF( ( " MEI %08x (LEN %u REG r%u DS %u U %u ITYPE %u %s) %s\r\n",
                                ( unsigned ) ulMEI,
                                ( unsigned ) ( ( ulMEI >> mpuMEI_LEN_SHIFT ) & mpuMEI_LEN_MASK ),
                                ( unsigned ) ( ( ulMEI >> mpuMEI_REG_SHIFT ) & mpuMEI_REG_MASK ),
                                ( unsigned ) ( ( ulMEI >> mpuMEI_DS_SHIFT ) & mpuMEI_DS_MASK ),
                                ( unsigned ) ( ( ulMEI >> mpuMEI_U_SHIFT ) & mpuMEI_U_MASK ),
                                ( unsigned ) ( ( ulMEI >> mpuMEI_ITYPE_SHIFT ) & mpuMEI_ITYPE_MASK ),
                                ( ( ( ulMEI >> mpuMEI_RW_SHIFT ) & mpuMEI_RW_MASK ) != mpuMEI_RW_READ ) ? "write" : "read",
                                ( xTestPass == pdTRUE ) ? "OK" : "NG" ) );
            }
        }
    }

    return xPass;
}

/*-----------------------------------------------------------*/

static void prvCheckTask( void * pvParameters )
{
    uint32_t ulLastShared = 0U;
    uint32_t ulLastLoops = 0U;
    uint32_t ulLastAbnormalLoops = 0U;
    uint32_t ulLastTick = 0U;
    uint32_t ulTest;
    uint32_t ulAbnormalFaults;
    BaseType_t xPass;
    BaseType_t xRegistersPrinted = pdFALSE;

    #if ( configNUMBER_OF_CORES > 1 )
        uint32_t ulLastRWLoops = 0U;
        uint32_t ulMigrations = 0U;
        uint32_t ulCore;
    #endif

    ( void ) pvParameters;

    /* The output of configPRINTF() can use interrupts: print after the scheduler has started. */
    configPRINTF( ( "MPU demo: start, %u PE(s)\r\n", ( unsigned ) configNUMBER_OF_CORES ) );

    for( ; ; )
    {
        vTaskDelay( pdMS_TO_TICKS( mpuCHECK_TASK_PERIOD_MS ) );

        xPass = pdTRUE;

        /* The unprivileged tasks make progress and the system calls of the MPU wrappers work. */
        if( ( ulSharedMemory[ 0 ] == ulLastShared ) || ( xROTaskStatus.ulLoops == ulLastLoops ) ||
            ( xROTaskStatus.ulTickCount == ulLastTick ) || ( xAbnormalStatus.ulLoops == ulLastAbnormalLoops ) )
        {
            xPass = pdFALSE;
        }

        #if ( configNUMBER_OF_CORES > 1 )
        {
            if( xRWTaskStatus.ulLoops == ulLastRWLoops )
            {
                xPass = pdFALSE;
            }
        }
        #endif

        /* Every loop of the RO task raised one expected fault per test. */
        for( ulTest = mpuTEST_WRITE_READ_ONLY; ulTest < mpuNUM_TESTS; ulTest++ )
        {
            if( xROTaskStatus.ulFaults[ ulTest ] < xROTaskStatus.ulLoops )
            {
                xPass = pdFALSE;
            }
        }

        if( ( xROTaskStatus.ulErrors != 0U ) || ( ulPrivilegedCanary != mpuPRIVILEGED_CANARY ) )
        {
            xPass = pdFALSE;
        }

        /* Every loop of the Abnormal task raised one expected fault per test. */
        ulAbnormalFaults = 0U;

        for( ulTest = mpuABN_WRITE_BYTE; ulTest < mpuNUM_ABN_TESTS; ulTest++ )
        {
            ulAbnormalFaults += xAbnormalStatus.ulFaults[ ulTest ];

            if( xAbnormalStatus.ulFaults[ ulTest ] < xAbnormalStatus.ulLoops )
            {
                xPass = pdFALSE;
            }
        }

        if( xAbnormalStatus.ulErrors != 0U )
        {
            xPass = pdFALSE;
        }

        #if ( configNUMBER_OF_CORES > 1 )
        {
            /* Every PE handled expected faults. Once the RW task has visited every PE, the RW task raised faults on every PE. */
            for( ulCore = 0U; ulCore < ( uint32_t ) configNUMBER_OF_CORES; ulCore++ )
            {
                if( ( ulMPUFaultsPerCore[ ulCore ] == 0U ) ||
                    ( ( ulMigrations > ( uint32_t ) configNUMBER_OF_CORES ) && ( xRWTaskStatus.ulFaultsPerCore[ ulCore ] == 0U ) ) )
                {
                    xPass = pdFALSE;
                }
            }

            if( xRWTaskStatus.ulErrors != 0U )
            {
                xPass = pdFALSE;
            }

            ulLastRWLoops = xRWTaskStatus.ulLoops;
        }
        #endif /* configNUMBER_OF_CORES > 1 */

        ulLastShared = ulSharedMemory[ 0 ];
        ulLastLoops = xROTaskStatus.ulLoops;
        ulLastAbnormalLoops = xAbnormalStatus.ulLoops;
        ulLastTick = xROTaskStatus.ulTickCount;

        /* The MPU exception registers of every abnormal access have the expected values. */
        if( prvCheckAbnormalRegisters( ( xRegistersPrinted == pdFALSE ) ? pdTRUE : pdFALSE ) == pdFALSE )
        {
            xPass = pdFALSE;
        }

        xRegistersPrinted = pdTRUE;

        ulMPUDemoChecks++;
        pcMPUDemoStatus = ( xPass == pdTRUE ) ? "PASS" : "FAIL";

        configPRINTF( ( "MPU demo: %s loops %u faults RO-write %u priv-read %u priv-write %u priv-exec %u errors %u | abnormal loops %u faults %u errors %u",
                        pcMPUDemoStatus,
                        ( unsigned ) xROTaskStatus.ulLoops,
                        ( unsigned ) xROTaskStatus.ulFaults[ mpuTEST_WRITE_READ_ONLY ],
                        ( unsigned ) xROTaskStatus.ulFaults[ mpuTEST_READ_PRIVILEGED ],
                        ( unsigned ) xROTaskStatus.ulFaults[ mpuTEST_WRITE_PRIVILEGED ],
                        ( unsigned ) xROTaskStatus.ulFaults[ mpuTEST_EXECUTE_PRIVILEGED ],
                        ( unsigned ) xROTaskStatus.ulErrors,
                        ( unsigned ) xAbnormalStatus.ulLoops,
                        ( unsigned ) ulAbnormalFaults,
                        ( unsigned ) xAbnormalStatus.ulErrors ) );

        #if ( configNUMBER_OF_CORES > 1 )
        {
            configPRINTF( ( " | RW loops %u errors %u migrations %u |",
                            ( unsigned ) xRWTaskStatus.ulLoops,
                            ( unsigned ) xRWTaskStatus.ulErrors,
                            ( unsigned ) ulMigrations ) );

            for( ulCore = 0U; ulCore < ( uint32_t ) configNUMBER_OF_CORES; ulCore++ )
            {
                configPRINTF( ( " PE%u faults %u RW %u", ( unsigned ) ulCore, ( unsigned ) ulMPUFaultsPerCore[ ulCore ],
                                ( unsigned ) xRWTaskStatus.ulFaultsPerCore[ ulCore ] ) );
            }

            /* Move the RW task to the next PE. The kernel handle of the RW task is the task buffer. */
            ulMigrations++;
            vTaskCoreAffinitySet( ( TaskHandle_t ) &xRWAccessTaskBuffer,
                                  mpuCORE_AFFINITY( ulMigrations % ( uint32_t ) configNUMBER_OF_CORES ) );
        }
        #endif /* configNUMBER_OF_CORES > 1 */

        configPRINTF( ( "\r\n" ) );
    }
}

/*-----------------------------------------------------------*/

void vStartMPUDemo( void )
{
    uint32_t ulIndex;

    static const TaskParameters_t xRWAccessTaskParameters =
    {
        .pvTaskCode     = prvRWAccessTask,
        .pcName         = "RWAccess",
        .usStackDepth   = mpuSTACK_DEPTH,
        .pvParameters   = NULL,
        .uxPriority     = mpuUSER_TASK_PRIORITY, /* No portPRIVILEGE_BIT: the task runs in User mode. */
        .puxStackBuffer = xRWAccessTaskStack,
        .xRegions       =
        {
            { ( void * ) ulSharedMemory, sizeof( ulSharedMemory ), tskMPU_REGION_READ_WRITE | tskMPU_REGION_EXECUTE_NEVER },
            #if ( configNUMBER_OF_CORES > 1 )
            { ( void * ) &xRWTaskStatus, sizeof( xRWTaskStatus ),  tskMPU_REGION_READ_WRITE | tskMPU_REGION_EXECUTE_NEVER },
            #else
            { NULL,                      0,                        0                                                      },
            #endif
            { NULL,                      0,                        0                                                      },
            { NULL,                      0,                        0                                                      }
        },
        .pxTaskBuffer   = &xRWAccessTaskBuffer
    };

    static const TaskParameters_t xROAccessTaskParameters =
    {
        .pvTaskCode     = prvROAccessTask,
        .pcName         = "ROAccess",
        .usStackDepth   = mpuSTACK_DEPTH,
        .pvParameters   = NULL,
        .uxPriority     = mpuUSER_TASK_PRIORITY,
        .puxStackBuffer = xROAccessTaskStack,
        .xRegions       =
        {
            { ( void * ) ulSharedMemory, sizeof( ulSharedMemory ), tskMPU_REGION_READ_ONLY | tskMPU_REGION_EXECUTE_NEVER  },
            { ( void * ) &xROTaskStatus, sizeof( xROTaskStatus ),  tskMPU_REGION_READ_WRITE | tskMPU_REGION_EXECUTE_NEVER },
            { NULL,                      0,                        0                                                      },
            { NULL,                      0,                        0                                                      }
        },
        .pxTaskBuffer   = &xROAccessTaskBuffer
    };

    static const TaskParameters_t xAbnormalTaskParameters =
    {
        .pvTaskCode     = prvAbnormalTask,
        .pcName         = "Abnormal",
        .usStackDepth   = mpuSTACK_DEPTH,
        .pvParameters   = NULL,
        .uxPriority     = mpuUSER_TASK_PRIORITY,
        .puxStackBuffer = xAbnormalTaskStack,
        .xRegions       =
        {
            { ( void * ) ulSharedMemory,   sizeof( ulSharedMemory ),  tskMPU_REGION_READ_ONLY | tskMPU_REGION_EXECUTE_NEVER  },
            { ( void * ) &xAbnormalStatus, sizeof( xAbnormalStatus ), tskMPU_REGION_READ_WRITE | tskMPU_REGION_EXECUTE_NEVER },
            { ( void * ) ulDataCode,       sizeof( ulDataCode ),      tskMPU_REGION_READ_WRITE | tskMPU_REGION_EXECUTE_NEVER },
            { NULL,                        0,                         0                                                      }
        },
        .pxTaskBuffer   = &xAbnormalTaskBuffer
    };

    #if ( configNUMBER_OF_CORES > 1 )
    {
        /*
         * Create the tasks with the kernel API, not with the MPU wrappers: the affinity is set at creation.
         * The unprivileged tasks do not use the task handles. The RW task starts on mpuRW_FIRST_CORE.
         */
        ( void ) xTaskCreateRestrictedStaticAffinitySet( &xRWAccessTaskParameters, mpuCORE_AFFINITY( mpuRW_FIRST_CORE ), NULL );
        ( void ) xTaskCreateRestrictedStaticAffinitySet( &xROAccessTaskParameters, mpuCORE_AFFINITY( mpuRO_CORE ), NULL );
        ( void ) xTaskCreateRestrictedStaticAffinitySet( &xAbnormalTaskParameters, mpuCORE_AFFINITY( mpuABNORMAL_CORE ), NULL );

        /* Create the privileged check task on PE0, for the output of configPRINTF(). */
        ( void ) xTaskCreateAffinitySet( prvCheckTask, "Check", mpuSTACK_DEPTH, NULL, mpuCHECK_TASK_PRIORITY | portPRIVILEGE_BIT,
                                         mpuCORE_AFFINITY( mpuCHECK_CORE ), NULL );
    }
    #else /* configNUMBER_OF_CORES > 1 */
    {
        /* Create an unprivileged task with RW access to ulSharedMemory. */
        ( void ) xTaskCreateRestrictedStatic( &xRWAccessTaskParameters, NULL );

        /* Create an unprivileged task with RO access to ulSharedMemory. */
        ( void ) xTaskCreateRestrictedStatic( &xROAccessTaskParameters, NULL );

        /* Create the unprivileged Abnormal task (abnormal accesses). */
        ( void ) xTaskCreateRestrictedStatic( &xAbnormalTaskParameters, NULL );

        /* Create the privileged check task. */
        ( void ) xTaskCreate( prvCheckTask, "Check", mpuSTACK_DEPTH, NULL, mpuCHECK_TASK_PRIORITY | portPRIVILEGE_BIT, NULL );
    }
    #endif /* configNUMBER_OF_CORES > 1 */

    ulPrivilegedCanary = mpuPRIVILEGED_CANARY;

    /* Fill ulDataCode with "jmp [lp]" instructions. */
    for( ulIndex = 0U; ulIndex < mpuDATA_CODE_WORDS; ulIndex++ )
    {
        ulDataCode[ ulIndex ] = mpuJMP_LP_OPCODES;
    }

    vTaskStartScheduler();
}

/*-----------------------------------------------------------*/

/* Returns the address to resume at for an expected fault of the RO task (or of the RW task), or 0. */
static uint32_t prvResumeROTaskFault( uint32_t ulTest,
                                      uint32_t ulCode,
                                      uint32_t ulFEPC,
                                      uint32_t ulMEA,
                                      uint32_t ulLP )
{
    uint32_t ulResume = 0U;

    switch( ulTest )
    {
        case mpuTEST_WRITE_READ_ONLY:

            if( ( ulCode == mpuFEIC_MDP ) && ( ulFEPC == ( uint32_t ) vMPUProbeWriteInstruction ) &&
                ( ulMEA == ( uint32_t ) &( ulSharedMemory[ 0 ] ) ) )
            {
                ulResume = ulFEPC + mpuPROBE_INSTRUCTION_SIZE;
            }

            break;

        case mpuTEST_READ_PRIVILEGED:

            if( ( ulCode == mpuFEIC_MDP ) && ( ulFEPC == ( uint32_t ) ulMPUProbeReadInstruction ) &&
                ( ulMEA == ( uint32_t ) &ulPrivilegedCanary ) )
            {
                ulResume = ulFEPC + mpuPROBE_INSTRUCTION_SIZE;
            }

            break;

        case mpuTEST_WRITE_PRIVILEGED:

            if( ( ulCode == mpuFEIC_MDP ) && ( ulFEPC == ( uint32_t ) vMPUProbeWriteInstruction ) &&
                ( ulMEA == ( uint32_t ) &ulPrivilegedCanary ) )
            {
                ulResume = ulFEPC + mpuPROBE_INSTRUCTION_SIZE;
            }

            break;

        case mpuTEST_EXECUTE_PRIVILEGED:

            if( ( ulCode == mpuFEIC_MIP ) && ( ulFEPC == ( uint32_t ) vMPUProbePrivilegedFunction ) )
            {
                ulResume = ulLP; /* Return to the caller of the function. */
            }

            break;

        default:
            break;
    }

    return ulResume;
}

/*-----------------------------------------------------------*/

/* Returns the address to resume at for an expected fault of the Abnormal task, or 0. */
static uint32_t prvResumeAbnormalTaskFault( uint32_t ulTest,
                                            uint32_t ulCode,
                                            uint32_t ulFEPC,
                                            uint32_t ulMEA,
                                            uint32_t ulLP )
{
    uint32_t ulResume = 0U;

    switch( ulTest )
    {
        case mpuABN_WRITE_BYTE:

            if( ( ulCode == mpuFEIC_MDP ) && ( ulFEPC == ( uint32_t ) vMPUProbeWriteByteInstruction ) &&
                ( ulMEA == mpuSHARED_ADDRESS( mpuABN_BYTE_OFFSET ) ) )
            {
                ulResume = ulFEPC + mpuPROBE_INSTRUCTION_SIZE;
            }

            break;

        case mpuABN_WRITE_HALF_WORD:

            if( ( ulCode == mpuFEIC_MDP ) && ( ulFEPC == ( uint32_t ) vMPUProbeWriteHalfWordInstruction ) &&
                ( ulMEA == mpuSHARED_ADDRESS( mpuABN_HALF_WORD_OFFSET ) ) )
            {
                ulResume = ulFEPC + mpuPROBE_INSTRUCTION_SIZE;
            }

            break;

        case mpuABN_WRITE_WORD:

            if( ( ulCode == mpuFEIC_MDP ) && ( ulFEPC == ( uint32_t ) vMPUProbeWriteInstruction ) &&
                ( ulMEA == mpuSHARED_ADDRESS( mpuABN_WORD_OFFSET ) ) )
            {
                ulResume = ulFEPC + mpuPROBE_INSTRUCTION_SIZE;
            }

            break;

        case mpuABN_EXECUTE_DATA:

            if( ( ulCode == mpuFEIC_MIP ) && ( ulFEPC == ( uint32_t ) ulDataCode ) )
            {
                ulResume = ulLP; /* Return to the caller of the data "code". */
            }

            break;

        case mpuABN_READ_PERIPHERAL:

            if( ( ulCode == mpuFEIC_MDP ) && ( ulFEPC == ( uint32_t ) ulMPUProbeReadInstruction ) &&
                ( ulMEA == mpuMSR_OSTM_ADDRESS ) )
            {
                ulResume = ulFEPC + mpuPROBE_INSTRUCTION_SIZE;
            }

            break;

        default:
            break;
    }

    return ulResume;
}

/*-----------------------------------------------------------*/

/*
 * Called by the MIP/MDP entry of the startup code on any PE with the fault registers and the LP of
 * the faulting code. Returns the address to resume at for an expected fault, or 0 for an unexpected fault.
 * The faulting task is the current task of the faulting PE.
 */
uint32_t ulMPUFaultHandler( uint32_t ulFEPC,
                            uint32_t ulFEIC,
                            uint32_t ulMEA,
                            uint32_t ulLP )
{
    uint32_t const ulMEI = portSTSR( mpuMEI_REGISTER_ID, mpuMEI_REGISTER_SEL );
    uint32_t const ulCode = mpuFEIC_NORMALIZE( ulFEIC ) & mpuFEIC_CODE_MASK;
    BaseType_t const xCore = ( BaseType_t ) portGET_CORE_ID();
    TaskHandle_t xTask = NULL;
    uint32_t ulTest;
    uint32_t ulResume = 0U;

    if( ( xCore >= 0 ) && ( xCore < configNUMBER_OF_CORES ) )
    {
        /*
         * The kernel API returns the TCB, which is the task buffer of a static task. xTaskGetCurrentTaskHandle()
         * would be the MPU wrapper, which returns an index of the kernel object pool.
         */
        xTask = xTaskGetCurrentTaskHandleForCore( xCore );
    }

    if( xTask == ( TaskHandle_t ) &xAbnormalTaskBuffer )
    {
        /* A fault matches an expected fault only with the expected instruction address and access address. */
        ulTest = xAbnormalStatus.ulExpectedFault;
        ulResume = prvResumeAbnormalTaskFault( ulTest, ulCode, ulFEPC, ulMEA, ulLP );

        if( ulResume != 0U )
        {
            /* Record the MPU exception registers and mark the fault as handled. */
            xAbnormalStatus.ulRegisters[ ulTest ][ mpuREG_FEIC ] = ulFEIC;
            xAbnormalStatus.ulRegisters[ ulTest ][ mpuREG_FEPC ] = ulFEPC;
            xAbnormalStatus.ulRegisters[ ulTest ][ mpuREG_MEA ] = ulMEA;
            xAbnormalStatus.ulRegisters[ ulTest ][ mpuREG_MEI ] = ulMEI;
            xAbnormalStatus.ulFaults[ ulTest ]++;
            xAbnormalStatus.ulExpectedFault = mpuTEST_NONE;
        }
    }
    else if( xTask == ( TaskHandle_t ) &xROAccessTaskBuffer )
    {
        ulTest = xROTaskStatus.ulExpectedFault;
        ulResume = prvResumeROTaskFault( ulTest, ulCode, ulFEPC, ulMEA, ulLP );

        if( ulResume != 0U )
        {
            /* Mark the fault as handled. */
            xROTaskStatus.ulFaults[ ulTest ]++;
            xROTaskStatus.ulExpectedFault = mpuTEST_NONE;
        }
    }

    #if ( configNUMBER_OF_CORES > 1 )
        else if( xTask == ( TaskHandle_t ) &xRWAccessTaskBuffer )
        {
            if( xRWTaskStatus.ulExpectedFault == mpuTEST_WRITE_PRIVILEGED )
            {
                ulResume = prvResumeROTaskFault( mpuTEST_WRITE_PRIVILEGED, ulCode, ulFEPC, ulMEA, ulLP );
            }

            if( ulResume != 0U )
            {
                xRWTaskStatus.ulFaultsPerCore[ xCore ]++;
                xRWTaskStatus.ulExpectedFault = mpuTEST_NONE;
            }
        }
    #endif /* configNUMBER_OF_CORES > 1 */
    else
    {
        /* Not a task of the demo: unexpected. */
    }

    if( ulResume != 0U )
    {
        ulMPUFaultsPerCore[ xCore ]++;
    }
    else
    {
        /* Unexpected fault: record the registers of the fault. The fault entry halts. */
        ulMPUUnexpectedFaultFEPC = ulFEPC;
        ulMPUUnexpectedFaultFEIC = ulFEIC;
        ulMPUUnexpectedFaultMEA = ulMEA;
        ulMPUUnexpectedFaultMEI = ulMEI;
        ulMPUUnexpectedFaultCore = ( uint32_t ) xCore;
    }

    return ulResume;
}

/*-----------------------------------------------------------*/

/* MPU ports require the application to provide the memory of the idle task of PE0. */
void vApplicationGetIdleTaskMemory( StaticTask_t ** ppxIdleTaskTCBBuffer,
                                    StackType_t ** ppxIdleTaskStackBuffer,
                                    configSTACK_DEPTH_TYPE * puxIdleTaskStackSize )
{
    static StaticTask_t xIdleTaskTCB;
    static StackType_t uxIdleTaskStack[ configMINIMAL_STACK_SIZE ];

    *ppxIdleTaskTCBBuffer = &xIdleTaskTCB;
    *ppxIdleTaskStackBuffer = uxIdleTaskStack;
    *puxIdleTaskStackSize = configMINIMAL_STACK_SIZE;
}

/*-----------------------------------------------------------*/

#if ( configNUMBER_OF_CORES > 1 )
    /* Memory of the passive idle tasks of PE1 to PEn. */
    void vApplicationGetPassiveIdleTaskMemory( StaticTask_t ** ppxIdleTaskTCBBuffer,
                                               StackType_t ** ppxIdleTaskStackBuffer,
                                               configSTACK_DEPTH_TYPE * puxIdleTaskStackSize,
                                               BaseType_t xPassiveIdleTaskIndex )
    {
        static StaticTask_t xIdleTaskTCBs[ configNUMBER_OF_CORES - 1 ];
        static StackType_t uxIdleTaskStacks[ configNUMBER_OF_CORES - 1 ][ configMINIMAL_STACK_SIZE ];

        *ppxIdleTaskTCBBuffer = &( xIdleTaskTCBs[ xPassiveIdleTaskIndex ] );
        *ppxIdleTaskStackBuffer = &( uxIdleTaskStacks[ xPassiveIdleTaskIndex ][ 0 ] );
        *puxIdleTaskStackSize = configMINIMAL_STACK_SIZE;
    }
#endif /* configNUMBER_OF_CORES > 1 */
