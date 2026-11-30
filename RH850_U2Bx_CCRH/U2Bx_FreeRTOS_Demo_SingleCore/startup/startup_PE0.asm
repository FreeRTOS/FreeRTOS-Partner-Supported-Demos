;-------------------------------------------------------------------------------
;-- File name: startup_PE0.asm
;-------------------------------------------------------------------------------
;-- Environment:
;--              Device:         U2B6
;--              IDE:            CS+ for CC, CC-RH V2.08.00 or later
;-------------------------------------------------------------------------------
;-- Startup of PE0: stack, C runtime initialization (data, bss),
;-- start of the other PEn, exception table of PE0 and jump to main().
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
MEVSIZE         .set 0x4

;-------------------------------------------------------------------------------
;-------------  Public / external symbols
;-------------------------------------------------------------------------------
    .public _RESET_PE0
    .public _stacktop
    .public _ulSpinlockWord
    .public __ex_entry_PE0

    .extern _RESET
    .extern _vStartPEn
    .extern __unused_isr
    .extern _vTRAP0_Handler
    .extern _vIrq_Handler
    .extern _g_vector_table_PE0
    .extern _main

    .extern __INITSCT_RH

;-------------------------------------------------------------------------------
;  Spinlock word of the SMP port (configSPINLOCK_ADDRESS)
;  The linker places the .mev_address section in Cluster RAM 0 (linker section settings -start).
;  The section is not initialized by the C runtime: coldreset.asm clears it.
;-------------------------------------------------------------------------------
    .section ".mev_address.bss", bss
    .align  4
_ulSpinlockWord:
    .ds     (MEVSIZE)

;-------------------------------------------------------------------------------
;  System stack of PE0 (Local RAM CPU0)
;  It is also the interrupt stack of PE0 (configPORT_ISR_STACK_TOPS).
;-------------------------------------------------------------------------------
    .section ".stack.bss", bss
    .align  8
    .ds     (STACKSIZE)
    .align  8
_stacktop:

;-------------------------------------------------------------------------------
;  Section initialization tables of the C runtime (__INITSCT_RH)
;  .data: copy from ROM (.data) to RAM (.data.R). .bss: clear.
;-------------------------------------------------------------------------------
    .section ".INIT_DSEC.const", const
    .align  4
    .dw     #__s.data, #__e.data, #__s.data.R

    .section ".INIT_BSEC.const", const
    .align  4
    .dw     #__s.bss, #__e.bss

;-------------------------------------------------------------------------------
;  Startup
;-------------------------------------------------------------------------------
    .section "STARTUP_CODE_PE0", text
    .align  4
_RESET_PE0:
    ;-- Initialization of the stack pointer
    mov     #_stacktop, sp

    ;-- Initialization of the global and element pointers
    mov     #__gp_data, gp
    mov     #__ep_data, ep

    ;-- Initialization of the RAM areas (copy of .data, clear of .bss)
    mov     #__s.INIT_DSEC.const, r6
    mov     #__e.INIT_DSEC.const, r7
    mov     #__s.INIT_BSEC.const, r8
    mov     #__e.INIT_BSEC.const, r9
    jarl32  __INITSCT_RH, lp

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
    mov     #_g_vector_table_PE0, r10
    ldsr    r10, 4, 1                   ; INTBP

    ;-- Set the EBASE register address,
    ;-- with the DV bit (direct vector) and RINT bit (reduced interrupt handling).
    mov     #__ex_entry_PE0, r10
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
    mov     #__exit_PE0, lp             ; lp <- __exit_PE0
    mov     #_main, r10
    ldsr    r10, 2, 0                   ; FEPC <- _main
    feret

__exit_PE0:
    br      __exit_PE0                  ; End of program

;-------------------------------------------------------------------------------
;  Exception table of PE0 (EBASE, 512-byte aligned)
;-------------------------------------------------------------------------------
    .section "ex_entry_PE0", const
    .align  512
__ex_entry_PE0:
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
    jr      __unused_isr                ; 0x0090 MIP/MDP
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

;-------------------------------------------------------------------------------
;  Dummy sections: the linker section settings (-start) list them
;-------------------------------------------------------------------------------
    .section ".data", data
.L.dummy.data:
    .section ".bss", bss
.L.dummy.bss:
    .section ".const", const
.L.dummy.const:
    .section ".text", text
.L.dummy.text:
