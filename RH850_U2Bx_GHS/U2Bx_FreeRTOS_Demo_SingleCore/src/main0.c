/***********************************************************************/
/*  FILE        : main0.c                                              */
/*  DATE        : Wed, Oct 16, 2024                                    */
/*  DESCRIPTION : Main Program                                         */
/*                                                                     */
/*  NOTE: THIS IS A TYPICAL EXAMPLE.                                   */
/***********************************************************************/

/* Standard includes. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

/* FreeRTOS includes. */
#include "FreeRTOS.h"
#include "task.h"

/* Demo includes. */
#include "TestRunner.h"

/*
 * Restore GHS warnings suppressed in FreeRTOSConfigSingleCore.h:
 *   550  - Set but never used.
 *   111  - Statement is unreachable.
 *   1721 - Identifier shadows a type.
 */
#if defined( __ghs__ )
    #pragma diag_default = 550, 111, 1721
#endif

/* Write protection of the standby controller registers. */
#define DISABLE_WRITE_KEY_CODE           ( 0xA5A5A500UL )
#define ENABLE_WRITE_KEY_CODE            ( 0xA5A5A501UL )
#define MSRKCPROT                        ( *( ( volatile uint32_t * ) 0xFF981710UL ) )
#define MSR_OSTM                         ( *( ( volatile uint32_t * ) 0xFF981180UL ) )

/* Enable MSR for OSTM. */
#define MSR_OSTM_ENABLE                  ( 0xFFFFFFC0UL )

/* Number of entries of the interrupt vector tables. */
#define RTOS_VECTOR_TABLE_MAX_ENTRIES    ( 1024 )

/*-----------------------------------------------------------*/

/* Type of an entry of the interrupt vector tables. */
typedef void (* int_vector_t)( void );

/*-----------------------------------------------------------*/

/* Entry points of the PEn, called from the startup code. */
int main( void );

#if ( configNUMBER_OF_CORES > 1 )
    void main_PE1( void );
#endif /* End of #if ( configNUMBER_OF_CORES > 1 ) */

#if ( configNUMBER_OF_CORES > 2 )
    void main_PE2( void );
#endif /* End of #if ( configNUMBER_OF_CORES > 2 ) */

/* Interrupt handlers of the port. */
extern void vPortTickISR( void );

#if ( configNUMBER_OF_CORES > 1 )
    extern void vPortIPIHandler( void );
#endif /* End of #if ( configNUMBER_OF_CORES > 1 ) */

/* System call table of the port. */
extern void vPortSetSCBTable( void );

#if ( configNUMBER_OF_CORES > 1 )

/*
 * Inter-processor interrupt (IPIR channel 1) of the port:
 *   Each function configures the PE calling the function, when the PE takes part in SMP scheduling (configCORE_ID_MASK).
 */
    extern void vPortSetupEIC1( void ); /* EIC1: Direct vector method, interrupt enabled, highest priority. */
    extern void vPortEIC1( void );      /* IPI1: Clear the flags, enable the requests from the other PEn. */

/* Start the other PEn through BOOTCTRL (coldreset.850). */
    extern void vStartPEn( void );
#endif /* End of #if ( configNUMBER_OF_CORES > 1 ) */

#if ( configCHECK_FOR_STACK_OVERFLOW > 0 )
    void vApplicationStackOverflowHook( TaskHandle_t xTask,
                                        char * pcTaskName );
#endif /* End of #if ( configCHECK_FOR_STACK_OVERFLOW > 0 ) */

/* Setup the peripheral guard. */
static void prvGuardInit( void );

/*-----------------------------------------------------------*/

/*
 * Interrupt vector table for PE0 (INTBP of PE0).
 * Mapping into the memory section ".inttable_PE0".
 */
#pragma ghs section rodata=".inttable_PE0"
const int_vector_t g_vector_table_PE0[ RTOS_VECTOR_TABLE_MAX_ENTRIES ] =
{
    #if ( configNUMBER_OF_CORES > 1 )
        [ 1 ] = vPortIPIHandler, /* Internal processor interrupt 1. */
    #endif /* End of #if ( configNUMBER_OF_CORES > 1 ) */
    [ 360 ] = vPortTickISR,      /* INTOSTM0TINT (OSTM0 interrupt). */
};

#if ( configNUMBER_OF_CORES > 1 )

/*
 * Interrupt vector table for PE1 (INTBP of PE1).
 * Mapping into the memory section ".inttable_PE1".
 */
    #pragma ghs section rodata=".inttable_PE1"
    const int_vector_t g_vector_table_PE1[ RTOS_VECTOR_TABLE_MAX_ENTRIES ] =
    {
        [ 1 ] = vPortIPIHandler, /* Internal processor interrupt 1. */
    };
#endif /* End of #if ( configNUMBER_OF_CORES > 1 ) */

#if ( configNUMBER_OF_CORES > 2 )

/*
 * Interrupt vector table for PE2 (INTBP of PE2).
 * Mapping into the memory section ".inttable_PE2".
 */
    #pragma ghs section rodata=".inttable_PE2"
    const int_vector_t g_vector_table_PE2[ RTOS_VECTOR_TABLE_MAX_ENTRIES ] =
    {
        [ 1 ] = vPortIPIHandler, /* Internal processor interrupt 1. */
    };
#endif /* End of #if ( configNUMBER_OF_CORES > 2 ) */

#pragma ghs section rodata=default

/*-----------------------------------------------------------*/

/* main function of PE0. */
int main( void )
{
    #if ( configNUMBER_OF_CORES > 1 )

        /*
         * The startup code and the GHS library have initialized the RAM and the C runtime before main(): start the
         * other PEn.
         */
        vStartPEn();
    #endif /* End of #if ( configNUMBER_OF_CORES > 1 ) */

    /*
     * The port uses the SYSCALL instruction to yield and to start the scheduler: set the system call table of the
     * port on this PE before the scheduler starts.
     */
    vPortSetSCBTable();

    prvGuardInit();

    #if ( configNUMBER_OF_CORES > 1 )
        /* Set up the IPIR interrupt (EIC1) of PE0. */
        vPortSetupEIC1();

        /* Configure the IPIR interrupt of PE0 to receive the requests from the other PEn. */
        vPortEIC1();
    #endif /* End of #if ( configNUMBER_OF_CORES > 1 ) */

    printf( "Start TESTING:\r\n" );
    asm ( "nop" );

    /* Test runner. */
    vStartTests();

    return 0;
}

/*-----------------------------------------------------------*/

#if ( configNUMBER_OF_CORES > 1 )
    /* main function of PE1. */
    void main_PE1( void )
    {
        /*
         * Set the system call table of the port on this PE (SCBP, SCCFG) before the scheduler starts on it. The
         * table is shared by the PEs and is also written by PE0 in main(), after the C runtime initialization.
         */
        vPortSetSCBTable();

        /* Set up the IPIR interrupt (EIC1) of PE1. */
        vPortSetupEIC1();

        /* Configure the IPIR interrupt of PE1 to receive the requests from the other PEn. */
        vPortEIC1();

        /* Enable the interrupts of the PE: PSW.ID is 1 after reset. */
        __EI();

        /* Do nothing: Wait for the request of PE0 to start the first task on PE1. */
        while( 1 )
        {
        }
    }
#endif /* End of #if ( configNUMBER_OF_CORES > 1 ) */

/*-----------------------------------------------------------*/

#if ( configNUMBER_OF_CORES > 2 )
    /* main function of PE2. */
    void main_PE2( void )
    {
        /*
         * Set the system call table of the port on this PE (SCBP, SCCFG) before the scheduler starts on it. The
         * table is shared by the PEs and is also written by PE0 in main(), after the C runtime initialization.
         */
        vPortSetSCBTable();

        /* Set up the IPIR interrupt (EIC1) of PE2. */
        vPortSetupEIC1();

        /* Configure the IPIR interrupt of PE2 to receive the requests from the other PEn. */
        vPortEIC1();

        /* Enable the interrupts of the PE: PSW.ID is 1 after reset. */
        __EI();

        /* Do nothing: Wait for the request of PE0 to start the first task on PE2. */
        while( 1 )
        {
        }
    }
#endif /* End of #if ( configNUMBER_OF_CORES > 2 ) */

/*-----------------------------------------------------------*/

#if ( configCHECK_FOR_STACK_OVERFLOW > 0 )
    void vApplicationStackOverflowHook( TaskHandle_t xTask,
                                        char * pcTaskName )
    {
        /* Check pcTaskName for the name of the offending task,
         * or pxCurrentTCB if pcTaskName has itself been corrupted. */
        ( void ) xTask;
        ( void ) pcTaskName;

        while( 1 )
        {
        }
    }
#endif /* End of #if ( configCHECK_FOR_STACK_OVERFLOW > 0 ) */

/*-----------------------------------------------------------*/

/* Setup peripheral guard to enable Read/Write. */
static void prvGuardInit( void )
{
    /* Release the write protection of Stndby controller register. */
    MSRKCPROT = ENABLE_WRITE_KEY_CODE;

    /* Enable OSTM. */
    MSR_OSTM &= MSR_OSTM_ENABLE;

    /* Set the write protection of Stndby controller registers. */
    MSRKCPROT = DISABLE_WRITE_KEY_CODE;
}

/*-----------------------------------------------------------*/
