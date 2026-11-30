;-------------------------------------------------------------------------------
;-- File name: startup_PEn.asm
;-------------------------------------------------------------------------------
;-- Environment:
;--              Device:         U2B6
;--              IDE:            CS+ for CC, CC-RH V2.08.00 or later
;-------------------------------------------------------------------------------
;-- Startup of PEn (n > 0): stack,
;-- exception table of PEn and jump to main_PEn().
;--
;-- PE0 starts PEn after the C runtime initialization (startup_PE0.asm):
;--   PEn does not initialize the RAM areas again.
;-------------------------------------------------------------------------------

;-------------------------------------------------------------------------------
;-------------  Macro
;-------------------------------------------------------------------------------
    ; Read PE1_USED and PE2_USED from memory_regions.inc.
$include "memory_regions.inc"

    ; PSW.CU0-2 and PSW.EBV.
CUx_EBV         .set 0x00078000
    ; EBASE.DV and EBASE.RINT.
EBASE_DV_RINT   .set 0x00000003
STACKSIZE       .set 0x1000

;-------------------------------------------------------------------------------
;-------------  Public / external symbols
;-------------------------------------------------------------------------------
    .public _RESET_PEn

    .extern _RESET
    .extern __unused_isr
    .extern _vTRAP0_Handler
    .extern _vIrq_Handler

$if (PE1_USED == 1)
    .extern _vMPUFaultEntry_PE1
$endif

$if (PE2_USED == 1)
    .extern _vMPUFaultEntry_PE2
$endif

$if (PE1_USED == 1)
    .public _PE1_stacktop
    .public __ex_entry_PE1
    .extern _g_vector_table_PE1
    .extern _main_PE1

;-------------------------------------------------------------------------------
;  System stack of PE1 (Local RAM CPU1)
;  It is also the interrupt stack of PE1 (configPORT_ISR_STACK_TOPS).
;-------------------------------------------------------------------------------
    .section ".stack_pe1.bss", bss
    .align  8
    .ds     (STACKSIZE)
    .align  8
_PE1_stacktop:
$endif

$if (PE2_USED == 1)
    .public _PE2_stacktop
    .public __ex_entry_PE2
    .extern _g_vector_table_PE2
    .extern _main_PE2

;-------------------------------------------------------------------------------
;  System stack of PE2 (Local RAM CPU2)
;  It is also the interrupt stack of PE2 (configPORT_ISR_STACK_TOPS).
;-------------------------------------------------------------------------------
    .section ".stack_pe2.bss", bss
    .align  8
    .ds     (STACKSIZE)
    .align  8
_PE2_stacktop:
$endif

;-------------------------------------------------------------------------------
;  Startup
;-------------------------------------------------------------------------------
    .section "STARTUP_CODE_PEn", text
    .align  4
_RESET_PEn:
    ;-- Initialization of the global and element pointers
    mov     #__gp_data, gp
    mov     #__ep_data, ep

;-------------  PEn Initialization
    stsr    0, r10, 2                   ; PEID.PEID

$if (PE1_USED == 1)
    cmp     1, r10
    bz      __PE1
$endif

$if (PE2_USED == 1)
    cmp     2, r10
    bz      __PE2
$endif

    ; Not used PE: wait.
__PEx:
    snooze
    br      __PEx

$if (PE2_USED == 1)
__PE2:
    ;-- Initialization of the interrupt base pointer
    mov     #_g_vector_table_PE2, r10
    ldsr    r10, 4, 1                   ; INTBP

    mov     #_PE2_stacktop, sp          ; Set the stack pointer
    mov     #__ex_entry_PE2, r10        ; EBASE register address
    mov     #_main_PE2, r12             ; Entry point of PE2
    br      __DONE
$endif

$if (PE1_USED == 1)
__PE1:
    ;-- Initialization of the interrupt base pointer
    mov     #_g_vector_table_PE1, r10
    ldsr    r10, 4, 1                   ; INTBP

    mov     #_PE1_stacktop, sp          ; Set the stack pointer
    mov     #__ex_entry_PE1, r10        ; EBASE register address
    mov     #_main_PE1, r12             ; Entry point of PE1
$endif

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
    mov     #__exit_PEn, lp             ; lp <- __exit_PEn
    ldsr    r12, 2, 0                   ; FEPC <- main_PEn
    feret

__exit_PEn:
    br      __exit_PEn                  ; End of program

$if (PE1_USED == 1)
;-------------------------------------------------------------------------------
;  Exception table of PE1 (EBASE, 512-byte aligned)
;-------------------------------------------------------------------------------
    .section "ex_entry_PE1", const
    .align  512
__ex_entry_PE1:
    jr      _RESET                      ; 0x0000 RESET
    .align  16
    jr      __unused_isr                ; 0x0010 SYSERR
    .align  16
    jr      __unused_isr                ; 0x0020 (R.F.U.)
    .align  16
    jr      __unused_isr                ; 0x0030 FETRAP
    .align  16
    jr      _vTRAP0_Handler             ; 0x0040 TRAP0
    .align  16
    jr      __unused_isr                ; 0x0050 TRAP1
    .align  16
    jr      __unused_isr                ; 0x0060 RIEX
    .align  16
    jr      __unused_isr                ; 0x0070 FPP/FPI
    .align  16
    jr      __unused_isr                ; 0x0080 UCPOP
    .align  16
    jr      _vMPUFaultEntry_PE1         ; 0x0090 MIP/MDP (startup_PE0.asm)
    .align  16
    jr      __unused_isr                ; 0x00A0 PIE
    .align  16
    jr      __unused_isr                ; 0x00B0 (R.F.U.)
    .align  16
    jr      __unused_isr                ; 0x00C0 MAE
    .align  16
    jr      __unused_isr                ; 0x00D0 (R.F.U.)
    .align  16
    jr      __unused_isr                ; 0x00E0 FENMI
    .align  16
    jr      __unused_isr                ; 0x00F0 FEINT
    .align  16
    jr      _vIrq_Handler               ; 0x0100 EIINTn: EBASE.RINT = 1, all
                                        ;        interrupts are handled here
$endif

$if (PE2_USED == 1)
;-------------------------------------------------------------------------------
;  Exception table of PE2 (EBASE, 512-byte aligned)
;-------------------------------------------------------------------------------
    .section "ex_entry_PE2", const
    .align  512
__ex_entry_PE2:
    jr      _RESET                      ; 0x0000 RESET
    .align  16
    jr      __unused_isr                ; 0x0010 SYSERR
    .align  16
    jr      __unused_isr                ; 0x0020 (R.F.U.)
    .align  16
    jr      __unused_isr                ; 0x0030 FETRAP
    .align  16
    jr      _vTRAP0_Handler             ; 0x0040 TRAP0
    .align  16
    jr      __unused_isr                ; 0x0050 TRAP1
    .align  16
    jr      __unused_isr                ; 0x0060 RIEX
    .align  16
    jr      __unused_isr                ; 0x0070 FPP/FPI
    .align  16
    jr      __unused_isr                ; 0x0080 UCPOP
    .align  16
    jr      _vMPUFaultEntry_PE2         ; 0x0090 MIP/MDP (startup_PE0.asm)
    .align  16
    jr      __unused_isr                ; 0x00A0 PIE
    .align  16
    jr      __unused_isr                ; 0x00B0 (R.F.U.)
    .align  16
    jr      __unused_isr                ; 0x00C0 MAE
    .align  16
    jr      __unused_isr                ; 0x00D0 (R.F.U.)
    .align  16
    jr      __unused_isr                ; 0x00E0 FENMI
    .align  16
    jr      __unused_isr                ; 0x00F0 FEINT
    .align  16
    jr      _vIrq_Handler               ; 0x0100 EIINTn: EBASE.RINT = 1, all
                                        ;        interrupts are handled here
$endif
