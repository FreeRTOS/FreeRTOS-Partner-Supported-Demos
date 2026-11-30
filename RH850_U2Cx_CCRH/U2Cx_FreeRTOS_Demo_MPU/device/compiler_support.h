/*===========================================================================*/
/* File name: compiler_support.h                                             */
/*===========================================================================*/
/* Environment:                                                              */
/*              IDE:            CS+ for CC V8.16.00                          */
/*              Compiler:       CC-RH V2.08.00 or later                      */
/*===========================================================================*/

#ifndef COMPILER_SUPPORT_H
#define COMPILER_SUPPORT_H

#if defined( __CCRH__ )
    #define DONT_REMOVE

    #define EIPC     0
    #define EIPSW    1
    #define FEPC     2
    #define FEPSW    3
    #define PSW      5
    #define FPSR     6
    #define FPEPC    7
    #define FPST     8
    #define FPCC     9
    #define FPCFG    10
    #define FPEC     11
    #define EIIC     13
    #define FEIC     14
    #define CTPC     16
    #define CTPSW    17
    #define CTBP     20
    #define EIWR     28
    #define FEWR     29

    #define DI()                  __DI()
    #define EI()                  __EI()
    #define HALT()                __halt()
    #define NOP()                 __nop()
    #define SYNCP()               __syncp()
    #define LDSR( regid, ret )    __ldsr( ( regid ), ( ret ) )
    #define STSR( regid )         __stsr( ( regid ) )

/*
 * Formatted output with a size limit:
 *   The CC-RH library does not provide vsnprintf().
 *   Use npf_vsnprintf() of nanoprintf version 0.6.0 (drivers/nanoprintf.h).
 *   Enable the field width and precision format specifiers, and disable the other optional ones.
 */
    #define NANOPRINTF_USE_FIELD_WIDTH_FORMAT_SPECIFIERS    1
    #define NANOPRINTF_USE_PRECISION_FORMAT_SPECIFIERS      1
    #define NANOPRINTF_USE_FLOAT_FORMAT_SPECIFIERS          0
    #define NANOPRINTF_USE_LARGE_FORMAT_SPECIFIERS          0
    #define NANOPRINTF_USE_SMALL_FORMAT_SPECIFIERS          0
    #define NANOPRINTF_USE_BINARY_FORMAT_SPECIFIERS         0
    #define NANOPRINTF_USE_WRITEBACK_FORMAT_SPECIFIERS      0
    #define NANOPRINTF_USE_ALT_FORM_FLAG                    0
    #include "nanoprintf.h"

    #define VSNPRINTF( buf, size, fmt, va )    npf_vsnprintf( ( buf ), ( size ), ( fmt ), ( va ) )
#else /* if defined( __CCRH__ ) */
    #error "This demo supports the Renesas CC-RH compiler for RH850 only."
#endif /* if defined( __CCRH__ ) */

#endif /* COMPILER_SUPPORT_H */
