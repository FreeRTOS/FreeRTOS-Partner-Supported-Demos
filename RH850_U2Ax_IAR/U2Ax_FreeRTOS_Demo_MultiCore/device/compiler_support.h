/*===========================================================================*/
/* File name: compiler_support.h                                             */
/*===========================================================================*/
/* Environment:                                                              */
/*              IDE:            IAR Embedded Workbench for RH850 V3.20.2     */
/*                              or later                                     */
/*===========================================================================*/

#ifndef COMPILER_SUPPORT_H
#define COMPILER_SUPPORT_H

#if defined( __ICCRH850__ )
    #include <intrinsics.h>

    #define DONT_REMOVE    __root
    #define PLACE_IN_SECTION( x )    @ x

    #define EIPC           0
    #define EIPSW          1
    #define FEPC           2
    #define FEPSW          3
    #define PSW            5
    #define FPSR           6
    #define FPEPC          7
    #define FPST           8
    #define FPCC           9
    #define FPCFG          10
    #define FPEC           11
    #define EIIC           13
    #define FEIC           14
    #define CTPC           16
    #define CTPSW          17
    #define CTBP           20
    #define EIWR           28
    #define FEWR           29

    #define DI()                               __disable_interrupt()
    #define EI()                               __enable_interrupt()
    #define HALT()                             __halt()
    #define NOP()                              __no_operation()
    #define SYNCP()                            __SYNCP()
    #define LDSR( regid, selid, val )          __LDSR( ( regid ), ( selid ), ( val ) )
    #define STSR( regid, selid )               __STSR( ( regid ), ( selid ) )

/* Formatted output with a size limit: vsnprintf() of the C library. */
    #define VSNPRINTF( buf, size, fmt, va )    vsnprintf( ( buf ), ( size ), ( fmt ), ( va ) )
#else /* if defined( __ICCRH850__ ) */
    #error "This demo supports the IAR C/C++ compiler for RH850 only."
#endif /* if defined( __ICCRH850__ ) */

#endif /* COMPILER_SUPPORT_H */
