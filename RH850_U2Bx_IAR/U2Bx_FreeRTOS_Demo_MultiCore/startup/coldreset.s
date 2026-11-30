;-------------------------------------------------------------------------------
;-- File name: coldreset.s
;-------------------------------------------------------------------------------
;-- Environment:
;--              Device:         U2B6
;--              IDE:            IAR Embedded Workbench for RH850 V3.20.2 or later
;-------------------------------------------------------------------------------
;-- Common reset entry of all PEn.
;--   - Reset vector table (RBASE = 0x00000000).
;--   - Register initialization of the PE that executes the reset.
;--   - PE0: Clears the RAM areas used by the application,
;--          then jumps to _RESET_PE0 (startup_PE0.s).
;--          PE0 starts the other PEn after the C runtime initialization, see _vStartPEn.
;--   - PEn (n > 0): Jumps to _RESET_PEn (startup_PEn.s).
;-------------------------------------------------------------------------------

;-------------------------------------------------------------------------------
;-------------  Macro
;-------------------------------------------------------------------------------
    ; Read PE1_USED and PE2_USED from memory_regions.h.
    #include "memory_regions.h"

#if (PE1_USED == 1)
    ; Boot control register: bit n = 1 starts PEn.
    #define BOOTCTRL_ADDR               0xFFFB2000
    #define BOOTCTRL_BC1                0x00000002

    ; Wait before the start of each PEn: 40000 iterations of at least one
    ; CPU clock cycle cover 100 us for a CPU clock up to 400 MHz.
    #define PE_START_WAIT_COUNT         40000

#if (PE2_USED == 1)
    #define BOOTCTRL_BC2                0x00000004
#endif
#endif

    ; RAM areas of the application (U2B6, see linker/memory_regions.icf).
    ; Local RAM (CPU0): start address, end address + 1.
    #define LOCAL_RAM_CPU0_ADDR         0xFDC00000
    #define LOCAL_RAM_CPU0_END          0xFDC10000

#if (PE1_USED == 1)
    ; Local RAM (CPU1): start address, end address + 1.
    #define LOCAL_RAM_CPU1_ADDR         0xFDA00000
    #define LOCAL_RAM_CPU1_END          0xFDA10000
#endif

#if (PE2_USED == 1)
    ; Local RAM (CPU2): start address, end address + 1.
    #define LOCAL_RAM_CPU2_ADDR         0xFD800000
    #define LOCAL_RAM_CPU2_END          0xFD810000
#endif

    ; Cluster RAM 0: start address, end address + 1.
    #define CLUSTER_RAM0_ADDR           0xFE000000
    #define CLUSTER_RAM0_END            0xFE058000

;-------------------------------------------------------------------------------
;-------------  Public / external symbols
;-------------------------------------------------------------------------------
    PUBLIC  _RESET
    PUBLIC  _vStartPEn
    PUBLIC  __unused_isr

    EXTERN  _RESET_PE0

#if (PE1_USED == 1)
    EXTERN  _RESET_PEn
#endif

;-------------------------------------------------------------------------------
;-------------  Reset vector table (RBASE = 0x00000000)
;-------------  Only RESET is used: EBASE of each PE is set in its startup
;-------------  file before the interrupts and exceptions are enabled.
;-------------------------------------------------------------------------------
    SECTION RESET:CODE:ROOT(9)
_RESET_VECTOR:
    jr      _RESET                      ; 0x0000 RESET
    ALIGN   4
    jr      __unused_isr                ; 0x0010 SYSERR
    ALIGN   4
    jr      __unused_isr                ; 0x0020 (R.F.U.)
    ALIGN   4
    jr      __unused_isr                ; 0x0030 FETRAP
    ALIGN   4
    jr      __unused_isr                ; 0x0040 TRAP0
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
    jr      __unused_isr                ; 0x0100 EIINTn (priority 0)

;-------------------------------------------------------------------------------
;-------------  Common startup routine
;-------------------------------------------------------------------------------
    SECTION .text:CODE:ROOT(2)
_RESET:
    ;--------------------------------
    ; Register initialization
    ;--------------------------------

    ;- General purpose registers
    mov     r0, r1                      ; r1  Assembler reserved register
    mov     r0, r2                      ; r2  Register for address and data variables
    mov     r0, r3                      ; r3  Stack pointer (SP)
    mov     r0, r4                      ; r4  Global pointer (GP)
    mov     r0, r5                      ; r5  Text pointer (TP)
    mov     r0, r6
    mov     r0, r7
    mov     r0, r8
    mov     r0, r9
    mov     r0, r10
    mov     r0, r11
    mov     r0, r12
    mov     r0, r13
    mov     r0, r14
    mov     r0, r15
    mov     r0, r16
    mov     r0, r17
    mov     r0, r18
    mov     r0, r19
    mov     r0, r20
    mov     r0, r21
    mov     r0, r22
    mov     r0, r23
    mov     r0, r24
    mov     r0, r25
    mov     r0, r26
    mov     r0, r27
    mov     r0, r28
    mov     r0, r29
    mov     r0, r30                     ; r30 Element pointer (EP)
    mov     r0, r31                     ; r31 Link pointer (LP)

    ;- Basic system registers
    ldsr    r0,  0, 0                   ; SR0,0  EIPC
    ldsr    r0,  2, 0                   ; SR2,0  FEPC
    ldsr    r0, 16, 0                   ; SR16,0 CTPC
    ldsr    r0, 28, 0                   ; SR28,0 EIWR
    ldsr    r0, 29, 0                   ; SR29,0 FEWR
    ldsr    r0,  3, 1                   ; SR3,1  EBASE
    ldsr    r0,  4, 1                   ; SR4,1  INTBP
    ldsr    r0,  6, 2                   ; SR6,2  MEA
    ldsr    r0,  8, 2                   ; SR8,2  MEI
    ldsr    r0, 18, 2                   ; SR18,2 RBIP

    ;- FPU system registers
    mov     0x00010020, r10             ; PSW.CU0 = 1 to write the FPU registers
                                        ; PSW.ID  = 1 to disable the EI level interrupts
    ldsr    r10, 5, 0                   ; SR5,0  PSW
    mov     0x00220000, r10             ; FPSR.FS = 1
    ldsr    r10, 6, 0                   ; SR6,0  FPSR
    ldsr    r0,  7, 0                   ; SR7,0  FPEPC
    ldsr    r0,  8, 0                   ; SR8,0  FPST
    ldsr    r0,  9, 0                   ; SR9,0  FPCC

    ;- MPU function registers
    ldsr    r0,  8, 5                   ; SR8,5  MCA
    ldsr    r0,  9, 5                   ; SR9,5  MCS
    ldsr    r0, 11, 5                   ; SR11,5 MCR

    mov     r0, r12
    stsr    2, r13, 5                   ; SR2,5 MPCFG: number of MPU areas - 1
    andi    31, r13, r13
    addi    1, r13, r13
_RESET_MPU_Loop:                        ; Initialize all MPU areas
    ldsr    r12, 16, 5                  ; SR16,5 MPIDX
    ldsr    r0, 20, 5                   ; SR20,5 MPLA
    ldsr    r0, 21, 5                   ; SR21,5 MPUA
    ldsr    r0, 22, 5                   ; SR22,5 MPAT
    addi    1, r12, r12
    cmp     r13, r12
    bne     _RESET_MPU_Loop

    ldsr    r0, 24, 5                   ; SR24,5 MPID0
    ldsr    r0, 25, 5                   ; SR25,5 MPID1
    ldsr    r0, 26, 5                   ; SR26,5 MPID2
    ldsr    r0, 27, 5                   ; SR27,5 MPID3
    ldsr    r0, 28, 5                   ; SR28,5 MPID4
    ldsr    r0, 29, 5                   ; SR29,5 MPID5
    ldsr    r0, 30, 5                   ; SR30,5 MPID6
    ldsr    r0, 31, 5                   ; SR31,5 MPID7
    ldsr    r0, 12, 5                   ; SR12,5 MCI

    ;- Cache operation function registers
    ldsr    r0, 16, 4                   ; SR16,4 ICTAGL
    ldsr    r0, 17, 4                   ; SR17,4 ICTAGH
    ldsr    r0, 18, 4                   ; SR18,4 ICDATL
    ldsr    r0, 19, 4                   ; SR19,4 ICDATH
    ldsr    r0, 28, 4                   ; SR28,4 ICERR

    ;- Virtualization support function system register
    ldsr    r0, 20, 1                   ; SR20,1 HVSB

    ;- Guest context registers
    ldsr    r0,  0, 9                   ; SR0,9  GMEIPC
    ldsr    r0,  2, 9                   ; SR2,9  GMFEPC
    ldsr    r0, 19, 9                   ; SR19,9 GMEBASE
    ldsr    r0, 20, 9                   ; SR20,9 GMINTBP
    ldsr    r0, 28, 9                   ; SR28,9 GMEIWR
    ldsr    r0, 29, 9                   ; SR29,9 GMFEWR
    ldsr    r0,  6, 9                   ; SR6,9  GMMEA
    ldsr    r0,  8, 9                   ; SR8,9  GMMEI

    ;--------------------------------
    ; Jump to the entry point of each PE
    ;--------------------------------
    stsr    0, r10, 2                   ; PEID.PEID
    cmp     0, r10
    bz      __start_PE0

#if (PE1_USED == 1)
    cmp     1, r10
    bz      __start_PE1
#endif

#if (PE2_USED == 1)
    cmp     2, r10
    bz      __start_PE2
#endif

    ; Not used PE: wait.
__start_PEx:
    snooze
    br      __start_PEx

#if (PE2_USED == 1)
__start_PE2:
    jr      _RESET_PEn                  ; PEn: RAM is already initialized by PE0
#endif

#if (PE1_USED == 1)
__start_PE1:
    jr      _RESET_PEn                  ; PEn: RAM is already initialized by PE0
#endif

__start_PE0:
    jarl    _hdwinit_PE0, lp            ; Initialize the RAM areas
    jr      _RESET_PE0                  ; PE0: C runtime initialization, then main()

;-------------------------------------------------------------------------------
;   _hdwinit_PE0
;   Clears the RAM areas of the application:
;     Clearing a RAM area also initializes the ECC of the RAM area.
;     The other PEn are not started yet.
;-------------------------------------------------------------------------------
_hdwinit_PE0:
    mov     lp, r14                     ; Save return address

    ; Cluster RAM 0 (data, bss, heap and spinlock word of the port).
    mov     CLUSTER_RAM0_ADDR, r6
    mov     CLUSTER_RAM0_END, r7
    jarl    _zeroclr4, lp

    ; Local RAM (CPU0): stack of PE0.
    mov     LOCAL_RAM_CPU0_ADDR, r6
    mov     LOCAL_RAM_CPU0_END, r7
    jarl    _zeroclr4, lp

#if (PE1_USED == 1)
    ; Local RAM (CPU1): stack of PE1.
    mov     LOCAL_RAM_CPU1_ADDR, r6
    mov     LOCAL_RAM_CPU1_END, r7
    jarl    _zeroclr4, lp
#endif

#if (PE2_USED == 1)
    ; Local RAM (CPU2): stack of PE2.
    mov     LOCAL_RAM_CPU2_ADDR, r6
    mov     LOCAL_RAM_CPU2_END, r7
    jarl    _zeroclr4, lp
#endif

    mov     r14, lp
    jmp     [lp]

;-------------------------------------------------------------------------------
;   _zeroclr4
;   Writes 0 to a RAM area.
;   r6 = start address, r7 = end address + 1.
;-------------------------------------------------------------------------------
_zeroclr4:
    br      _zeroclr4_check
_zeroclr4_loop:
    st.w    r0, 0[r6]
    add     4, r6
_zeroclr4_check:
    cmp     r6, r7
    bh      _zeroclr4_loop
    jmp     [lp]

;-------------------------------------------------------------------------------
;   void vStartPEn( void )
;   Called by PE0 (startup_PE0.s) after the C runtime initialization.
;   Starts the PEn that run FreeRTOS, one PEn after the other:
;     Waits 100 us, then sets BOOTCTRL.BCn of the next PEn.
;     The start-ups of two CPUs must be at least 100 us apart.
;     Source: RH850/U2B Group User's Manual: Hardware.
;   Uses r10 and r11 only.
;-------------------------------------------------------------------------------
_vStartPEn:
#if (PE1_USED == 1)
    syncm                               ; RAM initialization is visible to PEn
    mov     BOOTCTRL_ADDR, r11

    mov     PE_START_WAIT_COUNT, r10
_vStartPEn_wait_PE1:
    add     -1, r10
    bne     _vStartPEn_wait_PE1

    ld.w    0[r11], r10
    ori     BOOTCTRL_BC1, r10, r10
    st.w    r10, 0[r11]
    syncp

#if (PE2_USED == 1)
    mov     PE_START_WAIT_COUNT, r10
_vStartPEn_wait_PE2:
    add     -1, r10
    bne     _vStartPEn_wait_PE2

    ld.w    0[r11], r10
    ori     BOOTCTRL_BC2, r10, r10
    st.w    r10, 0[r11]
    syncp
#endif
#endif

    jmp     [lp]

;-------------------------------------------------------------------------------
;   Unused interrupt and exception handler
;-------------------------------------------------------------------------------
__unused_isr:
    br      __unused_isr

    END
