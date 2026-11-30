;-------------------------------------------------------------------------------
;-- File name: startup_PE0.s
;-------------------------------------------------------------------------------
;-- Environment:
;--              Device:         U2B6
;--              IDE:            IAR Embedded Workbench for RH850 V3.20.2 or later
;-------------------------------------------------------------------------------
;-- Startup of PE0: stack, C runtime initialization (data, bss),
;-- start of the other PEn, exception table of PE0 and jump to main().
;--
;-- Initialization of the privileged data and MPU fault entry (MIP/MDP) of all PEn.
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

    ; Size in bytes of the fault stack of each PE:
    ;   Keep the same value as mpuFAULT_STACK_WORDS * 4 in mpu_demo.c.
    #define mpuFAULT_STACK_SIZE 512

    ; Registers saved by the fault entry: r1, r2, r5 to r19, ep, lp and gp (20 words):
    ; The stack pointer stays 8-byte aligned.
    #define mpuFAULT_FRAME_SIZE 80

;-------------------------------------------------------------------------------
;-------------  Public / external symbols
;-------------------------------------------------------------------------------
    PUBLIC  _RESET_PE0
    PUBLIC  _stacktop
    PUBLIC  _ulSpinlockWord
    PUBLIC  __ex_entry_PE0

    PUBLIC  _vMPUFaultEntry_PE0

#if (PE1_USED == 1)
    PUBLIC  _vMPUFaultEntry_PE1
#endif

#if (PE2_USED == 1)
    PUBLIC  _vMPUFaultEntry_PE2
#endif

    EXTERN  _RESET
    EXTERN  _vStartPEn
    EXTERN  __unused_isr
    EXTERN  _vTRAP0_Handler
    EXTERN  _vIrq_Handler
    EXTERN  _g_vector_table_PE0
    EXTERN  _main

    EXTERN  _ulMPUFaultHandler
    EXTERN  _ulMPUFaultStack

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

    ;-- Initialization of the RAM areas (copy of .data, clear of .bss, also for the privileged data)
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
;  MPU fault entry of every PE: MIP and MDP, FE level, EBASE + 0x90.
;  The code is in the privileged flash region.
;
;  Each PE has its own stack in ulMPUFaultStack[ PEID ]:
;    Faults on several PEn at the same time do not share a stack.
;    The MIP/MDP vector of PEn jumps to _vMPUFaultEntry_PEn.
;    _vMPUFaultEntry_PEn loads the top of the stack of PEn.
;    _vMPUFaultEntry_PEn then continues in _vMPUFaultEntry.
;
;  Save on the fault stack of the PE:
;    r1, r6 to r19 and lp: Scratch registers of the IAR calling convention.
;    r2, r5, ep and gp: Other registers of the faulting code.
;
;  A task in User mode can change GP and TP:
;    Save the GP and TP of the faulting code.
;    Load the GP and TP values of the startup code before the call.
;    Restore the GP and TP of the faulting code before FERET.
;
;  Call ulMPUFaultHandler( FEPC, FEIC, MEA, LP ) of mpu_demo.c:
;    The return value is the resume address of an expected fault of the demo.
;    0 means an unexpected fault: The entry halts in _vMPUFaultEntry_Halt.
;
;  FEPSW is not changed: FERET returns to the mode of the faulting code.
;-------------------------------------------------------------------------------
    SECTION privileged_functions:CODE:NOROOT(2)
_vMPUFaultEntry_PE0:
    ldsr    sp, 29, 0                   ; FEWR <- stack pointer of the faulting code
    mov     _ulMPUFaultStack + (mpuFAULT_STACK_SIZE * 1), sp
    br      _vMPUFaultEntry

#if (PE1_USED == 1)
_vMPUFaultEntry_PE1:
    ldsr    sp, 29, 0                   ; FEWR <- stack pointer of the faulting code
    mov     _ulMPUFaultStack + (mpuFAULT_STACK_SIZE * 2), sp
    br      _vMPUFaultEntry
#endif

#if (PE2_USED == 1)
_vMPUFaultEntry_PE2:
    ldsr    sp, 29, 0                   ; FEWR <- stack pointer of the faulting code
    mov     _ulMPUFaultStack + (mpuFAULT_STACK_SIZE * 3), sp
    br      _vMPUFaultEntry
#endif

_vMPUFaultEntry:
    addi    -mpuFAULT_FRAME_SIZE, sp, sp
    st.w    r1,   0[sp]
    st.w    r2,   4[sp]
    st.w    r5,   8[sp]                 ; tp: TP of the faulting code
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
    mov     __iar_static_base$$GP, gp   ; GP value of the startup code
    mov     __iar_static_base$$TP, tp   ; TP value of the startup code
    stsr    2, r6, 0                    ; FEPC: Address of the instruction that caused the violation
    stsr    14, r7, 0                   ; FEIC: Exception cause (90H or 98H MIP, 91H or 99H MDP)
    stsr    6, r8, 2                    ; MEA: Violation address
    mov     lp, r9                      ; LP: Return address of an execute probe.
    jarl    _ulMPUFaultHandler, lp
    cmp     r0, r10
    bz      _vMPUFaultEntry_Halt
    ldsr    r10, 2, 0                   ; FEPC <- resume address
    ld.w     0[sp], r1
    ld.w     4[sp], r2
    ld.w     8[sp], r5                  ; TP of the faulting code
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
    jr      _vMPUFaultEntry_PE0         ; 0x0090 MIP/MDP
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
