/*
 * Copyright (C) 2026 Renesas Electronics Corporation.
 *
 * SPDX-License-Identifier: MIT
 */

#ifndef FREERTOS_CONFIG_H
#define FREERTOS_CONFIG_H

/*
 * The port assembler files (portasm.S, mpu_wrappers_v2_asm.S) include this file too: the IAR assembler runs the
 * C preprocessor. Keep the C declarations in the !defined( __IAR_SYSTEMS_ASM__ ) blocks, and define here every
 * macro that mpu_wrappers_v2_asm.S tests (configUSE_*, INCLUDE_*): the assembler does not read the default values
 * of FreeRTOS.h.
 */

/*
 * Suppress IAR warnings raised by upstream FreeRTOS kernel code:
 *   Pa082 - Order of volatile accesses.
 *   Pe550 - Set but never used.
 *   Pe111 - Intentional unreachable code after configASSERT in port.c.
 *   Be006 - Possible conflict for section "privileged_data": tasks.c and heap_4.c place initialized and
 *           zero-initialized PRIVILEGED_DATA objects in this section. The linker initializes each object
 *           ("initialize by copy { rw }", see INIT TABLE in the map file).
 */
#if defined( __ICCRH850__ )
    #pragma diag_suppress = Pa082, Pe550, Pe111, Be006
#endif

/*
 * configENABLE_FPU, configENABLE_FXU, configENABLE_MPU, configUSE_MPU_WRAPPERS_V1 and the PEn selection (PE1_USED,
 * PE2_USED) are in memory_regions.h, which the startup files and the port assembler files read too.
 */
#include "memory_regions.h"

#if !defined( __IAR_SYSTEMS_ASM__ )
    #include <stdint.h>

/* UART output of configPRINTF() (RLIN30). */
    #include "Config_UART0.h"
#endif

/* RTOS tick timer of the port: OSTM0 (INTOSTM0TINT, EIINT360). */
#define configOSTM0_EIC_ADDRESS                    ( 0xFFF802D0UL )
#define configOSTM0_CMP_ADDRESS                    ( 0xFFBF0000UL )
#define configOSTM0_CTL_ADDRESS                    ( 0xFFBF0020UL )
#define configOSTM0_TS_ADDRESS                     ( 0xFFBF0014UL )

/* Clock and tick. */
#define configTIMER_CLOCK_HZ                       ( 20000000UL ) /* 20MHz */
#define configTICK_RATE_HZ                         ( ( TickType_t ) 1000 )
#define configTIMER_INT_PRIORITY                   portINT_PRIORITY_LEVEL14

/* Scheduler. */
#define configUSE_PREEMPTION                       1
#define configUSE_TIME_SLICING                     1
#define configMAX_PRIORITIES                       5
#define configMINIMAL_STACK_SIZE                   ( ( uint16_t ) 256 )
#define configMAX_TASK_NAME_LEN                    ( 10 )
#define configTICK_TYPE_WIDTH_IN_BITS              TICK_TYPE_WIDTH_32_BITS
#define configUSE_TIMERS                           0
#define configUSE_IDLE_HOOK                        0
#define configUSE_TICK_HOOK                        0
#define configUSE_MALLOC_FAILED_HOOK               0
#define configCHECK_FOR_STACK_OVERFLOW             0
#define configUSE_TASK_NOTIFICATIONS               1
#define configUSE_MUTEXES                          1
#define configUSE_RECURSIVE_MUTEXES                0
#define configUSE_COUNTING_SEMAPHORES              0
#define configUSE_QUEUE_SETS                       0
#define configUSE_CO_ROUTINES                      0
#define configUSE_TRACE_FACILITY                   0
#define configUSE_STATS_FORMATTING_FUNCTIONS       0
#define configGENERATE_RUN_TIME_STATS              0
#define configUSE_APPLICATION_TASK_TAG             0
#define configQUEUE_REGISTRY_SIZE                  0
#define configNUM_THREAD_LOCAL_STORAGE_POINTERS    0
#define configUSE_EVENT_GROUPS                     1
#define configUSE_STREAM_BUFFERS                   1
#define configUSE_PORT_OPTIMISED_TASK_SELECTION    0

#if ( configNUMBER_OF_CORES > 1 )

/*
 * Keep 0 when more than one PE runs FreeRTOS.
 * With 1, the idle tasks keep the other PEn busy and the tick can be delayed.
 */
    #define configIDLE_SHOULD_YIELD              0
    #define configRUN_MULTIPLE_PRIORITIES        1
    #define configUSE_CORE_AFFINITY              1
    #define configTICK_CORE                      0
    #define configUSE_TASK_PREEMPTION_DISABLE    0
    #define configUSE_PASSIVE_IDLE_HOOK          0

/* PEn that run FreeRTOS: PE0 to PE(configNUMBER_OF_CORES - 1). */
    #define configCORE_ID_MASK                   ( 1UL | ( PE1_USED * ( 1UL << 1 ) ) | ( PE2_USED * ( 1UL << 2 ) ) )

/* Spinlock word of the SMP port: word 0 of the .mev_address section in Cluster RAM 0 (startup_PE0.s, linker configuration file). */
    #if !defined( __IAR_SYSTEMS_ASM__ )
        extern uint32_t ulSpinlockWord;
    #endif
    #define configSPINLOCK_ADDRESS     ( &ulSpinlockWord )
#else /* if ( configNUMBER_OF_CORES > 1 ) */
    #define configIDLE_SHOULD_YIELD    1
#endif /* configNUMBER_OF_CORES > 1 */

/* Memory. */
#define configSUPPORT_STATIC_ALLOCATION                           1
#define configSUPPORT_DYNAMIC_ALLOCATION                          1
#define configKERNEL_PROVIDED_STATIC_MEMORY                       0
#define configTOTAL_HEAP_SIZE                                     ( ( size_t ) ( 16 * 1024 ) )

/*
 * Settings of the MPU and the MPU wrappers.
 * The demo runs only with the MPU enabled: Keep configENABLE_MPU at 1 in memory_regions.h.
 * Select the MPU wrapper with configUSE_MPU_WRAPPERS_V1 in memory_regions.h:
 *   0: MPU wrapper V2, the default of FreeRTOS.
 *   1: MPU wrapper V1.
 *
 * FreeRTOS uses configTOTAL_MPU_REGIONS MPU regions for the kernel, the task stack and the task regions (xRegions).
 * configSYSTEM_CALL_STACK_SIZE and configPROTECTED_KERNEL_OBJECT_POOL_SIZE apply only to the MPU wrapper V2.
 */
#define configTOTAL_MPU_REGIONS                                   8
#define configSYSTEM_CALL_STACK_SIZE                              256 /* Words per task. */
#define configPROTECTED_KERNEL_OBJECT_POOL_SIZE                   16  /* Maximum number of kernel objects. */
#define configENABLE_ACCESS_CONTROL_LIST                          0
#define configINCLUDE_APPLICATION_DEFINED_PRIVILEGED_FUNCTIONS    0

/* Interrupt stacks: the system stack of each PE (startup_PE0.s, startup_PEn.s). */
#if !defined( __IAR_SYSTEMS_ASM__ )
    extern uint32_t stacktop[];

    #if ( configNUMBER_OF_CORES > 1 )
        extern uint32_t PE1_stacktop[];
    #endif

    #if ( configNUMBER_OF_CORES > 2 )
        extern uint32_t PE2_stacktop[];
    #endif
#endif

#if ( configNUMBER_OF_CORES == 3 )
    #define configPORT_ISR_STACK_TOPS               \
    {                                               \
        ( UBaseType_t ) ( uintptr_t ) stacktop,     \
        ( UBaseType_t ) ( uintptr_t ) PE1_stacktop, \
        ( UBaseType_t ) ( uintptr_t ) PE2_stacktop  \
    }
#elif ( configNUMBER_OF_CORES == 2 )
    #define configPORT_ISR_STACK_TOPS              \
    {                                              \
        ( UBaseType_t ) ( uintptr_t ) stacktop,    \
        ( UBaseType_t ) ( uintptr_t ) PE1_stacktop \
    }
#else /* if ( configNUMBER_OF_CORES == 3 ) */
    #define configPORT_ISR_STACK_TOPS          \
    {                                          \
        ( UBaseType_t ) ( uintptr_t ) stacktop \
    }
#endif /* configNUMBER_OF_CORES == 3 */

/* API. All the INCLUDE_ macros that mpu_wrappers_v2_asm.S tests and the demo uses are set here. */
#define INCLUDE_vTaskDelay                   1
#define INCLUDE_xTaskDelayUntil              1
#define INCLUDE_xTaskGetCurrentTaskHandle    1

#define configPRINTF( X )    R_Config_UART0_Printf X
#define configASSERT( x )    if( ( x ) == 0 ) { portDISABLE_INTERRUPTS(); for( ; ; ) {} }

#endif /* FREERTOS_CONFIG_H */
