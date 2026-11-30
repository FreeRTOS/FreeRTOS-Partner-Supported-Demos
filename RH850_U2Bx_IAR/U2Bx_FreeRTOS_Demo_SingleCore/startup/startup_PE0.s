;-------------------------------------------------------------------------------
;-- File name: startup_PE0.s
;-------------------------------------------------------------------------------
;-- Environment:
;--              Device:         U2B6
;--              IDE:            IAR Embedded Workbench for RH850 V3.20.2 or later
;-------------------------------------------------------------------------------
;-- Startup of PE0: stack, C runtime initialization (data, bss),
;-- start of the other PEn, exception table of PE0 and jump to main().
;-------------------------------------------------------------------------------

;-------------------------------------------------------------------------------
;-------------  Macro
;-------------------------------------------------------------------------------
    ; Read PE1_USED and PE2_USED from memory_regions.h.
    #include "memory_regions.h"

    ; PSW.CU0-2 and PSW.EBV.
    #define CUx_EBV         0x00078000
    ; EBASE.DV and EBASE.RINT.
    #define EBASE_DV_RINT   0x00000003
    #define STACKSIZE       0x1000
    #define MEVSIZE         0x4

;-------------------------------------------------------------------------------
;-------------  Public / external symbols
;-------------------------------------------------------------------------------
    PUBLIC  _RESET_PE0
    PUBLIC  _stacktop
    PUBLIC  _ulSpinlockWord
    PUBLIC  __ex_entry_PE0

    EXTERN  _RESET
    EXTERN  _vStartPEn
    EXTERN  __unused_isr
    EXTERN  _vTRAP0_Handler
    EXTERN  _vIrq_Handler
    EXTERN  _g_vector_table_PE0
    EXTERN  _main

    EXTERN  ___iar_data_init2
    EXTERN  Region$$Table$$Base
    EXTERN  Region$$Table$$Limit
    EXTERN  __iar_static_base$$GP
    EXTERN  __iar_static_base$$TP
    EXTERN  __iar_static_base$$EP

;-------------------------------------------------------------------------------
;  Spinlock word of the SMP port (configSPINLOCK_ADDRESS)
;  The linker places the .mev_address section in Cluster RAM 0 (linker/memory_regions.icf).
;  The section is not initialized by the C runtime: coldreset.s clears it.
;-------------------------------------------------------------------------------
    SECTION .mev_address:DATA:ROOT(2)
_ulSpinlockWord:
    DS8     MEVSIZE

;-------------------------------------------------------------------------------
;  System stack of PE0 (Local RAM CPU0)
;  It is also the interrupt stack of PE0 (configPORT_ISR_STACK_TOPS).
;-------------------------------------------------------------------------------
    SECTION `.stack`:DATA:ROOT(3)
    DS8     STACKSIZE
_stacktop:

;-------------------------------------------------------------------------------
;  Startup
;-------------------------------------------------------------------------------
    SECTION .text:CODE:ROOT(2)
_RESET_PE0:
    ;-- Initialization of the stack pointer
    mov     _stacktop, sp

    ;-- Initialization of the global, text and element pointers
    mov     __iar_static_base$$GP, gp
    mov     __iar_static_base$$TP, tp
    mov     __iar_static_base$$EP, ep

    ;-- Initialization of the RAM areas (copy of .data, clear of .bss)
    mov     Region$$Table$$Base, r6
    mov     Region$$Table$$Limit, r7
    jarl    ___iar_data_init2, lp

    ;-- Start the other PEn: all the shared data is initialized now.
    jarl    _vStartPEn, lp

    ;-- FXU system registers
    mov     0x00030020, r10             ; PSW.CU1 = 1 to write the FXU registers
                                        ; PSW.ID  = 1 to disable the EI level interrupts
    ldsr    r10, 5, 0                   ; SR5,0  PSW
    mov     0x00220000, r10             ; FXSR.FS = 1
    ldsr    r10, 6, 10                  ; SR6,10  FXSR
    ldsr    r0,  8, 10                  ; SR8,10  FXST
    ldsr    r0, 12, 10                  ; SR12,10 FXXC
    ldsr    r0, 13, 10                  ; SR13,10 FXXP

;-------------  PE0 Initialization
    ;-- Initialization of the interrupt base pointer
    mov     _g_vector_table_PE0, r10
    ldsr    r10, 4, 1                   ; INTBP

    ;-- Set the EBASE register address,
    ;-- with the DV bit (direct vector) and RINT bit (reduced interrupt handling).
    mov     __ex_entry_PE0, r10
    mov     EBASE_DV_RINT, r11
    or      r11, r10
    ldsr    r10, 3, 1                   ; EBASE
    synci

    ;-- Set 1 to PSW.EBV -> RBASE != EBASE
    ;-- Set 1 to PSW.CU0, CU1 and CU2
    stsr    5, r10, 0                   ; PSW
    mov     CUx_EBV, r11
    or      r11, r10
    ldsr    r10, 5, 0                   ; PSW
    synci

    ;-- Jump to main() through FERET, with the current PSW.
    stsr    5, r10, 0                   ; r10 <- PSW
    ldsr    r10, 3, 0                   ; FEPSW <- r10
    mov     __exit_PE0, lp              ; lp <- __exit_PE0
    mov     _main, r10
    ldsr    r10, 2, 0                   ; FEPC <- _main
    feret

__exit_PE0:
    br      __exit_PE0                  ; End of program

;-------------------------------------------------------------------------------
;  Exception table of PE0 (EBASE, 512-byte aligned)
;-------------------------------------------------------------------------------
    SECTION ex_entry_PE0:CODE:ROOT(9)
__ex_entry_PE0:
    jr      _RESET                      ; 0x0000 RESET
    ALIGN   4
    jr      __unused_isr                ; 0x0010 SYSERR
    ALIGN   4
    jr      __unused_isr                ; 0x0020 (R.F.U.)
    ALIGN   4
    jr      __unused_isr                ; 0x0030 FETRAP
    ALIGN   4
    jr      _vTRAP0_Handler             ; 0x0040 TRAP0
    ALIGN   4
    jr      __unused_isr                ; 0x0050 TRAP1
    ALIGN   4
    jr      __unused_isr                ; 0x0060 RIEX
    ALIGN   4
    jr      __unused_isr                ; 0x0070 FPP/FPI
    ALIGN   4
    jr      __unused_isr                ; 0x0080 UCPOP
    ALIGN   4
    jr      __unused_isr                ; 0x0090 MIP/MDP
    ALIGN   4
    jr      __unused_isr                ; 0x00A0 PIE
    ALIGN   4
    jr      __unused_isr                ; 0x00B0 (R.F.U.)
    ALIGN   4
    jr      __unused_isr                ; 0x00C0 MAE
    ALIGN   4
    jr      __unused_isr                ; 0x00D0 (R.F.U.)
    ALIGN   4
    jr      __unused_isr                ; 0x00E0 FENMI
    ALIGN   4
    jr      __unused_isr                ; 0x00F0 FEINT
    ALIGN   4
    jr      _vIrq_Handler               ; 0x0100 EIINTn: EBASE.RINT = 1, all
                                        ;        interrupts are handled here

    END
