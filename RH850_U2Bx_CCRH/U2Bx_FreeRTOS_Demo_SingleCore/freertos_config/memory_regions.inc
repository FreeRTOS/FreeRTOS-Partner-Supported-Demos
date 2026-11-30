; Settings for the assembler files: port (portasm.s) and startup (coldreset.asm, startup_PE0.asm, startup_PEn.asm).
; Keep these values the same as in memory_regions.h.

; PEn running FreeRTOS: PE0 only. Keep PE1_USED and PE2_USED at 0 (same values as in memory_regions.h).
PE1_USED                  .set 0x0
PE2_USED                  .set 0x0

; Number of PEn running FreeRTOS: PE0 only (same value as in memory_regions.h).
configNUMBER_OF_CORES     .set (1 + PE1_USED + PE2_USED)

; FPU and FXU (RH850/U2B6 has an FXU on PE0 only, see memory_regions.h).
configENABLE_FPU          .set 0x1
configENABLE_FXU          .set 0x1

; No MPU.
configENABLE_MPU          .set 0x0
configUSE_MPU_WRAPPERS_V1 .set 0x0
