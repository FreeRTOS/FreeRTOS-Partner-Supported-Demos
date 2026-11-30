/*
 * FreeRTOS V202212.00
 * Copyright (C) 2020 Amazon.com, Inc. or its affiliates. All Rights Reserved.
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy of
 * this software and associated documentation files (the "Software"), to deal in
 * the Software without restriction, including without limitation the rights to
 * use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
 * the Software, and to permit persons to whom the Software is furnished to do so,
 * subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
 * FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
 * COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
 * IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
 * CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
 *
 * https://www.FreeRTOS.org
 * https://github.com/FreeRTOS
 *
 */

/***********************************************************************/
/*  FILE        : main0.c                                              */
/*  DATE        : Tue, Nov 10, 2026                                    */
/*  DESCRIPTION : Main Program                                         */
/*                                                                     */
/*  NOTE: THIS IS A TYPICAL EXAMPLE.                                   */
/***********************************************************************/

/* Standard includes. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>

/* Device and compiler includes. */
#include "iodefine.h"
#include "compiler_support.h"

/* FreeRTOS includes. */
#include "FreeRTOS.h"
#include "task.h"

/* Demo includes. */
#include "mpu_demo.h"
#include "Config_UART0.h"

/*
 * Restore IAR warnings suppressed in FreeRTOSConfig.h:
 *   Pa082 - Order of volatile accesses.
 *   Pe550 - Set but never used.
 *   Pe111 - Statement is unreachable.
 *   Be006 - Possible conflict for a section.
 */
#if defined( __ICCRH850__ )
    #pragma diag_default = Pa082, Pe550, Pe111, Be006
#endif

/* Peripheral guard registers. */
#if defined( PBG11H1 )
    #undef PBG11H1
    #define PBG11H1    ( 0xFF8B1600UL )
#endif

#if defined( PBG50 )
    #undef PBG50
    #define PBG50    ( 0xFFC7A300UL )
#endif

#if defined( PBG51 )
    #undef PBG51
    #define PBG51    ( 0xFFC7A400UL )
#endif

/* PBGnPROT0_m. */
#define PBG11PROT0( m )    ( *( volatile uint32_t * ) ( PBG11H1 + m * 0x08UL ) )
#define PBG51PROT0( m )    ( *( volatile uint32_t * ) ( PBG51 + m * 0x08UL ) )
#define PBG50PROT0( m )    ( *( volatile uint32_t * ) ( PBG50 + m * 0x08UL ) )

/* Write protection of the standby controller registers. */
#define DISABLE_WRITE_KEY_CODE    ( 0xA5A5A500UL )
#define ENABLE_WRITE_KEY_CODE     ( 0xA5A5A501UL )
#define MSRKCPROT                 ( *( ( volatile uint32_t * ) 0xFF981710UL ) )
#define MSR_OSTM                  ( *( ( volatile uint32_t * ) 0xFF981180UL ) )

/* PE Guard base addresses (PE0 and PE1 in Cluster 0, PE2 in Cluster 1). */
#if defined( GUARD_PE0CL0 )
    #undef GUARD_PE0CL0
    #define GUARD_PE0CL0    ( 0xFFC6C000UL )
#endif

#if defined( GUARD_PE1CL0 )
    #undef GUARD_PE1CL0
    #define GUARD_PE1CL0    ( 0xFFC6C100UL )
#endif

#if defined( GUARD_PE2CL1 )
    #undef GUARD_PE2CL1
    #define GUARD_PE2CL1    ( 0xFFC6C200UL )
#endif

/* PE Guard write unlock register. */
#define PEGKCPROT_PE0    ( *( ( volatile uint32_t * ) GUARD_PE0CL0 ) )
#define PEGKCPROT_PE1    ( *( ( volatile uint32_t * ) GUARD_PE1CL0 ) )
#define PEGKCPROT_PE2    ( *( ( volatile uint32_t * ) GUARD_PE2CL1 ) )

/* PE Guard protection setting of channel m. */
#define PEGPROT0( m )    ( *( volatile uint32_t * ) ( GUARD_PE0CL0 + 0x40UL + m * 0x10UL ) )
#define PEGPROT1( m )    ( *( volatile uint32_t * ) ( GUARD_PE1CL0 + 0x40UL + m * 0x10UL ) )
#define PEGPROT2( m )    ( *( volatile uint32_t * ) ( GUARD_PE2CL1 + 0x40UL + m * 0x10UL ) )

/* Enable MSR for OSTM. */
#define MSR_OSTM_ENABLE                  ( 0xFFFFFFC0UL )

/* Number of entries of the interrupt vector tables. */
#define RTOS_VECTOR_TABLE_MAX_ENTRIES    ( 1024 )

/*-----------------------------------------------------------*/

/* Type of an entry of the interrupt vector tables. */
typedef void (* int_vector_t)( void );

/* Transmission completion flag for UART0. */
uint32_t uart0_tx_completed_flag = 0U;

/*-----------------------------------------------------------*/

/* Entry points of the PEn, called from the startup code. */
int main( void );

#if ( configNUMBER_OF_CORES > 1 )
    void main_PE1( void );
#endif /* End of #if ( configNUMBER_OF_CORES > 1 ) */

#if ( configNUMBER_OF_CORES > 2 )
    void main_PE2( void );
#endif /* End of #if ( configNUMBER_OF_CORES > 2 ) */

/* Interrupt handlers of the port and of the UART driver. */
extern void vPortTickISR( void );
extern void r_Config_UART0_interrupt_send( void );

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
#endif /* End of #if ( configNUMBER_OF_CORES > 1 ) */

/* Callback of the UART driver. */
void r_Config_UART0_callback_sendend( void );

/* Setup the peripheral guard. */
static void prvGuardInit( void );

/*-----------------------------------------------------------*/

/*
 * Interrupt vector table for PE0 (INTBP of PE0).
 * Mapping into the memory section ".inttable_PE0".
 */
const int_vector_t g_vector_table_PE0[ RTOS_VECTOR_TABLE_MAX_ENTRIES ] PLACE_IN_SECTION( ".inttable_PE0" ) =
{
    #if ( configNUMBER_OF_CORES > 1 )
        [ 1 ] = vPortIPIHandler,             /* Internal processor interrupt 1. */
    #endif /* End of #if ( configNUMBER_OF_CORES > 1 ) */
    [ 360 ] = vPortTickISR,                  /* INTOSTM0TINT (OSTM0 interrupt). */
    [ 621 ] = r_Config_UART0_interrupt_send, /* EIC621: INTRLIN30UR0 (RLIN30 transmit interrupt). */
};

#if ( configNUMBER_OF_CORES > 1 )

/*
 * Interrupt vector table for PE1 (INTBP of PE1).
 * Mapping into the memory section ".inttable_PE1".
 */
    const int_vector_t g_vector_table_PE1[ RTOS_VECTOR_TABLE_MAX_ENTRIES ] PLACE_IN_SECTION( ".inttable_PE1" ) =
    {
        [ 1 ] = vPortIPIHandler, /* Internal processor interrupt 1. */
    };
#endif /* End of #if ( configNUMBER_OF_CORES > 1 ) */

#if ( configNUMBER_OF_CORES > 2 )

/*
 * Interrupt vector table for PE2 (INTBP of PE2).
 * Mapping into the memory section ".inttable_PE2".
 */
    const int_vector_t g_vector_table_PE2[ RTOS_VECTOR_TABLE_MAX_ENTRIES ] PLACE_IN_SECTION( ".inttable_PE2" ) =
    {
        [ 1 ] = vPortIPIHandler, /* Internal processor interrupt 1. */
    };
#endif /* End of #if ( configNUMBER_OF_CORES > 2 ) */

/*-----------------------------------------------------------*/

/* main function of PE0. */
int main( void )
{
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

    /* Init uart peripheral. */
    R_Config_UART0_Create();

    /* Start uart peripheral. */
    R_Config_UART0_Start();

    /* MPU demo: create the tasks, then start the scheduler. */
    vStartMPUDemo();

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
        EI();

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
        EI();

        /* Do nothing: Wait for the request of PE0 to start the first task on PE2. */
        while( 1 )
        {
        }
    }
#endif /* End of #if ( configNUMBER_OF_CORES > 2 ) */

/*-----------------------------------------------------------*/

/* UART0 transmit complete callback function. */
void r_Config_UART0_callback_sendend( void )
{
    /* Start user code for r_Config_UART0_callback_sendend. */
    uart0_tx_completed_flag = 1U;
}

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
