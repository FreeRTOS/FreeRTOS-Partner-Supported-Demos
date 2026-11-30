;-------------------------------------------------------------------------------
;-- File name: startup_PE0.asm
;-------------------------------------------------------------------------------
;-- Environment:
;--              Device:         U2B6
;--              IDE:            CS+ for CC, CC-RH V2.08.00 or later
;-------------------------------------------------------------------------------
;-- Startup of PE0: stack, C runtime initialization (data, bss),
;-- start of the other PEn, exception table of PE0 and jump to main().
;--
;-- Initialization of the privileged data and MPU fault entry (MIP/MDP) of all PEn.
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

    ; Size in bytes of the fault stack of each PE:
    ;   Keep the same value as mpuFAULT_STACK_WORDS * 4 in mpu_demo.c.
mpuFAULT_STACK_SIZE .set 512

    ; Registers saved by the fault entry: r1, r2, r5 to r19, ep, lp and gp (20 words).
mpuFAULT_FRAME_SIZE .set 80

;-------------------------------------------------------------------------------
;-------------  Public / external symbols
;-------------------------------------------------------------------------------
    .public _RESET_PE0
    .public _stacktop
    .public _ulSpinlockWord
    .public __ex_entry_PE0

    .public _vMPUFaultEntry_PE0

$if (PE1_USED == 1)
    .public _vMPUFaultEntry_PE1
$endif

$if (PE2_USED == 1)
    .public _vMPUFaultEntry_PE2
$endif

    .extern _RESET
    .extern _vStartPEn
    .extern __unused_isr
    .extern _vTRAP0_Handler
    .extern _vIrq_Handler
    .extern _g_vector_table_PE0
    .extern _main

    .extern _ulMPUFaultHandler
    .extern _ulMPUFaultStack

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
;  The same for privileged_data.data and privileged_data.bss.
;-------------------------------------------------------------------------------
    .section ".INIT_DSEC.const", const
    .align  4
    .dw     #__s.data, #__e.data, #__s.data.R
    .dw     #__sprivileged_data.data, #__eprivileged_data.data, #__sprivileged_data.data.R

    .section ".INIT_BSEC.const", const
    .align  4
    .dw     #__s.bss, #__e.bss
    .dw     #__sprivileged_data.bss, #__eprivileged_data.bss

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

    ;-- Initialization of the RAM areas (copy of .data, clear of .bss, also for the privileged data)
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
;  MPU fault entry of every PE: MIP and MDP, FE level, EBASE + 0x90.
;  The code is in the privileged flash region.
;
;  Each PE has its own stack in ulMPUFaultStack[ PEID ]:
;    Faults on several PEn at the same time do not share a stack.
;    The MIP/MDP vector of PEn jumps to _vMPUFaultEntry_PEn.
;    _vMPUFaultEntry_PEn loads the top of the stack of PEn.
;    _vMPUFaultEntry_PEn then continues in _vMPUFaultEntry.
;
;  Save the caller-saved registers of the CC-RH ABI and gp on the fault stack of the PE.
;
;  A task in User mode can change GP:
;    Save the GP of the faulting code.
;    Load the GP value of the startup code before the call.
;    Restore the GP of the faulting code before FERET.
;
;  Call ulMPUFaultHandler( FEPC, FEIC, MEA, LP ) of mpu_demo.c:
;    The return value is the resume address of an expected fault of the demo.
;    0 means an unexpected fault: The entry halts in _vMPUFaultEntry_Halt.
;
;  FEPSW is not changed: FERET returns to the mode of the faulting code.
;-------------------------------------------------------------------------------
    .section "privileged_functions.text", text
    .align  2
_vMPUFaultEntry_PE0:
    ldsr    sp, 29, 0                   ; FEWR <- stack pointer of the faulting code
    mov     #_ulMPUFaultStack + (mpuFAULT_STACK_SIZE * 1), sp
    br      _vMPUFaultEntry

$if (PE1_USED == 1)
_vMPUFaultEntry_PE1:
    ldsr    sp, 29, 0                   ; FEWR <- stack pointer of the faulting code
    mov     #_ulMPUFaultStack + (mpuFAULT_STACK_SIZE * 2), sp
    br      _vMPUFaultEntry
$endif

$if (PE2_USED == 1)
_vMPUFaultEntry_PE2:
    ldsr    sp, 29, 0                   ; FEWR <- stack pointer of the faulting code
    mov     #_ulMPUFaultStack + (mpuFAULT_STACK_SIZE * 3), sp
    br      _vMPUFaultEntry
$endif

_vMPUFaultEntry:
    addi    -mpuFAULT_FRAME_SIZE, sp, sp
    $nowarning
    st.w    r1,   0[sp]                 ; r1: Assembler reserved register of the faulting code.
    $warning
    st.w    r2,   4[sp]
    st.w    r5,   8[sp]
    st.w    r6,  12[sp]
    st.w    r7,  16[sp]
    st.w    r8,  20[sp]
    st.w    r9,  24[sp]
    st.w    r10, 28[sp]
    st.w    r11, 32[sp]
    st.w    r12, 36[sp]
    st.w    r13, 40[sp]
    st.w    r14, 44[sp]
    st.w    r15, 48[sp]
    st.w    r16, 52[sp]
    st.w    r17, 56[sp]
    st.w    r18, 60[sp]
    st.w    r19, 64[sp]
    st.w    ep,  68[sp]
    st.w    lp,  72[sp]
    st.w    gp,  76[sp]                 ; gp: GP of the faulting code
    mov     #__gp_data, gp              ; GP value of the startup code
    stsr    2, r6, 0                    ; FEPC: Address of the instruction that caused the violation
    stsr    14, r7, 0                   ; FEIC: Exception cause (90H or 98H MIP, 91H or 99H MDP)
    stsr    6, r8, 2                    ; MEA: Violation address
    mov     lp, r9                      ; LP: Return address of an execute probe.
    jarl    _ulMPUFaultHandler, lp
    cmp     r0, r10
    be      _vMPUFaultEntry_Halt
    ldsr    r10, 2, 0                   ; FEPC <- resume address
    $nowarning
    ld.w     0[sp], r1
    $warning
    ld.w     4[sp], r2
    ld.w     8[sp], r5
    ld.w    12[sp], r6
    ld.w    16[sp], r7
    ld.w    20[sp], r8
    ld.w    24[sp], r9
    ld.w    28[sp], r10
    ld.w    32[sp], r11
    ld.w    36[sp], r12
    ld.w    40[sp], r13
    ld.w    44[sp], r14
    ld.w    48[sp], r15
    ld.w    52[sp], r16
    ld.w    56[sp], r17
    ld.w    60[sp], r18
    ld.w    64[sp], r19
    ld.w    68[sp], ep
    ld.w    72[sp], lp
    ld.w    76[sp], gp                  ; GP of the faulting code
    stsr    29, sp, 0                   ; sp <- FEWR: Stack pointer of the faulting code
    feret

    ; Unexpected MPU fault: ulMPUUnexpectedFault* (mpu_demo.c) hold the registers of the fault.
_vMPUFaultEntry_Halt:
    br      _vMPUFaultEntry_Halt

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
    jr      _vMPUFaultEntry_PE0         ; 0x0090 MIP/MDP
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
