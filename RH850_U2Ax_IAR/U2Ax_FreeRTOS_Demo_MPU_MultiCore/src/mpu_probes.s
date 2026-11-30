;-------------------------------------------------------------------------------
;-- Copyright (C) 2026 Renesas Electronics Corporation.
;--
;-- SPDX-License-Identifier: MIT
;-------------------------------------------------------------------------------

;-------------------------------------------------------------------------------
;-- Memory access probes of the RH850/U2Ax MPU demo (mpu_demo.c), IAR.
;--
;-- Each access that may raise an MPU exception is a single 4-byte instruction
;-- (format VII, disp16) with a global label, so that the fault handler can check
;-- that an expected fault comes from the expected instruction and resume at the
;-- next one. This replaces the decoding of the instruction length done by the
;-- fault handler of the ARM mpu_demo.c. Same probes as src/mpu_probes.asm of the
;-- CC-RH demos and src/mpu_probes.850 of the GHS demos, without the direct
;-- SYSCALL probe (see README.md).
;-------------------------------------------------------------------------------

    #define mpuPROBE_MARKER     0x5A5A5A5A

    PUBLIC  _vMPUProbeWrite
    PUBLIC  _vMPUProbeWriteInstruction
    PUBLIC  _vMPUProbeWriteByte
    PUBLIC  _vMPUProbeWriteByteInstruction
    PUBLIC  _vMPUProbeWriteHalfWord
    PUBLIC  _vMPUProbeWriteHalfWordInstruction
    PUBLIC  _ulMPUProbeRead
    PUBLIC  _ulMPUProbeReadInstruction
    PUBLIC  _vMPUProbePrivilegedFunction

;-------------------------------------------------------------------------------
;-- Code of the unprivileged flash region, executed by the unprivileged tasks.
;-------------------------------------------------------------------------------
    SECTION .text:CODE:NOROOT(2)

;-- void vMPUProbeWrite( volatile uint32_t * pulAddress, uint32_t ulValue );
_vMPUProbeWrite:
_vMPUProbeWriteInstruction:
    st.w    r7, 0[r6]
    jmp     [lp]

;-- void vMPUProbeWriteByte( volatile uint8_t * pucAddress, uint32_t ulValue );
_vMPUProbeWriteByte:
_vMPUProbeWriteByteInstruction:
    st.b    r7, 0[r6]
    jmp     [lp]

;-- void vMPUProbeWriteHalfWord( volatile uint16_t * pusAddress, uint32_t ulValue );
_vMPUProbeWriteHalfWord:
_vMPUProbeWriteHalfWordInstruction:
    st.h    r7, 0[r6]
    jmp     [lp]

;-- uint32_t ulMPUProbeRead( const volatile uint32_t * pulAddress );
;-- Returns mpuPROBE_MARKER when the read is blocked by the MPU.
_ulMPUProbeRead:
    mov     mpuPROBE_MARKER, r10
_ulMPUProbeReadInstruction:
    ld.w    0[r6], r10
    jmp     [lp]

;-------------------------------------------------------------------------------
;-- Code of the privileged flash region (kernel code).
;-- An unprivileged task that calls this function must raise an MIP exception.
;-------------------------------------------------------------------------------
    SECTION privileged_functions:CODE:NOROOT(2)

;-- void vMPUProbePrivilegedFunction( void );
_vMPUProbePrivilegedFunction:
    jmp     [lp]

    END
