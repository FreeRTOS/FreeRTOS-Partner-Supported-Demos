;-------------------------------------------------------------------------------
;-- File name: startup_PEn.s
;-------------------------------------------------------------------------------
;-- Environment:
;--              Device:         U2B6
;--              IDE:            IAR Embedded Workbench for RH850 V3.20.2 or later
;-------------------------------------------------------------------------------
;-- Startup of PEn (n > 0): stack,
;-- exception table of PEn and jump to main_PEn().
;--
;-- PE0 starts PEn after the C runtime initialization (startup_PE0.s):
;--   PEn does not initialize the RAM areas again.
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

;-------------------------------------------------------------------------------
;-------------  Public / external symbols
;-------------------------------------------------------------------------------
    PUBLIC  _RESET_PEn

    EXTERN  _RESET
    EXTERN  __unused_isr
    EXTERN  _vTRAP0_Handler
    EXTERN  _vIrq_Handler

    EXTERN  __iar_static_base$$GP
    EXTERN  __iar_static_base$$TP
    EXTERN  __iar_static_base$$EP

#if (PE1_USED == 1)
    PUBLIC  _PE1_stacktop
    PUBLIC  __ex_entry_PE1
    EXTERN  _g_vector_table_PE1
    EXTERN  _main_PE1

    EXTERN  _vMPUFaultEntry_PE1

;-------------------------------------------------------------------------------
;  System stack of PE1 (Local RAM CPU1)
;  It is also the interrupt stack of PE1 (configPORT_ISR_STACK_TOPS).
;-------------------------------------------------------------------------------
    SECTION `.stack_pe1`:DATA:ROOT(3)
    DS8     STACKSIZE
_PE1_stacktop:
#endif

#if (PE2_USED == 1)
    PUBLIC  _PE2_stacktop
    PUBLIC  __ex_entry_PE2
    EXTERN  _g_vector_table_PE2
    EXTERN  _main_PE2

    EXTERN  _vMPUFaultEntry_PE2

;-------------------------------------------------------------------------------
;  System stack of PE2 (Local RAM CPU2)
;  It is also the interrupt stack of PE2 (configPORT_ISR_STACK_TOPS).
;-------------------------------------------------------------------------------
    SECTION `.stack_pe2`:DATA:ROOT(3)
    DS8     STACKSIZE
_PE2_stacktop:
#endif

;-------------------------------------------------------------------------------
;  Startup
;-------------------------------------------------------------------------------
    SECTION .text:CODE:ROOT(2)
_RESET_PEn:
    ;-- Initialization of the global, text and element pointers
    mov     __iar_static_base$$GP, gp
    mov     __iar_static_base$$TP, tp
    mov     __iar_static_base$$EP, ep

;-------------  PEn Initialization
    stsr    0, r10, 2                   ; PEID.PEID

#if (PE1_USED == 1)
    cmp     1, r10
    bz      __PE1
#endif

#if (PE2_USED == 1)
    cmp     2, r10
    bz      __PE2
#endif

    ; Not used PE: wait.
__PEx:
    snooze
    br      __PEx

#if (PE2_USED == 1)
__PE2:
    ;-- Initialization of the interrupt base pointer
    mov     _g_vector_table_PE2, r10
    ldsr    r10, 4, 1                   ; INTBP

    mov     _PE2_stacktop, sp           ; Set the stack pointer
    mov     __ex_entry_PE2, r10         ; EBASE register address
    mov     _main_PE2, r12              ; Entry point of PE2
    br      __DONE
#endif

#if (PE1_USED == 1)
__PE1:
    ;-- Initialization of the interrupt base pointer
    mov     _g_vector_table_PE1, r10
    ldsr    r10, 4, 1                   ; INTBP

    mov     _PE1_stacktop, sp           ; Set the stack pointer
    mov     __ex_entry_PE1, r10         ; EBASE register address
    mov     _main_PE1, r12              ; Entry point of PE1
#endif

__DONE:
    ;-- Set the EBASE register address,
    ;-- with the DV bit (direct vector) and RINT bit (reduced interrupt handling).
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

    ;-- Jump to main_PEn() through FERET, with the current PSW.
    stsr    5, r10, 0                   ; r10 <- PSW
    ldsr    r10, 3, 0                   ; FEPSW <- r10
    mov     __exit_PEn, lp              ; lp <- __exit_PEn
    ldsr    r12, 2, 0                   ; FEPC <- main_PEn
    feret

__exit_PEn:
    br      __exit_PEn                  ; End of program

#if (PE1_USED == 1)
;-------------------------------------------------------------------------------
;  Exception table of PE1 (EBASE, 512-byte aligned)
;-------------------------------------------------------------------------------
    SECTION ex_entry_PE1:CODE:ROOT(9)
__ex_entry_PE1:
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
    jr      _vMPUFaultEntry_PE1         ; 0x0090 MIP/MDP (startup_PE0.s)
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
#endif

#if (PE2_USED == 1)
;-------------------------------------------------------------------------------
;  Exception table of PE2 (EBASE, 512-byte aligned)
;-------------------------------------------------------------------------------
    SECTION ex_entry_PE2:CODE:ROOT(9)
__ex_entry_PE2:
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
    jr      _vMPUFaultEntry_PE2         ; 0x0090 MIP/MDP (startup_PE0.s)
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
#endif

    END
