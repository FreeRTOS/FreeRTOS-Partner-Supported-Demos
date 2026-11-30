;-------------------------------------------------------------------------------
;-- Copyright (C) 2026 Renesas Electronics Corporation.
;--
;-- SPDX-License-Identifier: MIT
;-------------------------------------------------------------------------------

;-------------------------------------------------------------------------------
;-- Memory access probes of the RH850/U2Cx MPU demo (mpu_demo.c), CC-RH.
;--
;-- Each access that may raise an MPU exception is a single 4-byte instruction
;-- (format VII, disp16) with a global label, so that the fault handler can check
;-- that an expected fault comes from the expected instruction and resume at the
;-- next one. This replaces the decoding of the instruction length done by the
;-- fault handler of the ARM mpu_demo.c. Same probes as src/mpu_probes.850 of the
;-- GHS demos, without the direct SYSCALL probe (see README.md).
;-------------------------------------------------------------------------------

mpuPROBE_MARKER     .set 0x5A5A5A5A

;-------------------------------------------------------------------------------
;-- Code of the unprivileged flash region, executed by the unprivileged tasks.
;-------------------------------------------------------------------------------
    .section ".text", text
    .align  2

;-- void vMPUProbeWrite( volatile uint32_t * pulAddress, uint32_t ulValue );
    .public _vMPUProbeWrite
    .public _vMPUProbeWriteInstruction
_vMPUProbeWrite:
_vMPUProbeWriteInstruction:
    st.w    r7, 0[r6]
    jmp     [lp]

;-- void vMPUProbeWriteByte( volatile uint8_t * pucAddress, uint32_t ulValue );
    .public _vMPUProbeWriteByte
    .public _vMPUProbeWriteByteInstruction
_vMPUProbeWriteByte:
_vMPUProbeWriteByteInstruction:
    st.b    r7, 0[r6]
    jmp     [lp]

;-- void vMPUProbeWriteHalfWord( volatile uint16_t * pusAddress, uint32_t ulValue );
    .public _vMPUProbeWriteHalfWord
    .public _vMPUProbeWriteHalfWordInstruction
_vMPUProbeWriteHalfWord:
_vMPUProbeWriteHalfWordInstruction:
    st.h    r7, 0[r6]
    jmp     [lp]

;-- uint32_t ulMPUProbeRead( const volatile uint32_t * pulAddress );
;-- Returns mpuPROBE_MARKER when the read is blocked by the MPU.
    .public _ulMPUProbeRead
    .public _ulMPUProbeReadInstruction
_ulMPUProbeRead:
    mov     mpuPROBE_MARKER, r10
_ulMPUProbeReadInstruction:
    ld.w    0[r6], r10
    jmp     [lp]

;-------------------------------------------------------------------------------
;-- Code of the privileged flash region (kernel code).
;-- An unprivileged task that calls this function must raise an MIP exception.
;-------------------------------------------------------------------------------
    .section "privileged_functions.text", text
    .align  2

;-- void vMPUProbePrivilegedFunction( void );
    .public _vMPUProbePrivilegedFunction
_vMPUProbePrivilegedFunction:
    jmp     [lp]
