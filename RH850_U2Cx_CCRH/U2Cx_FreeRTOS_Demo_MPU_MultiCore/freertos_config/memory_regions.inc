; Settings for the assembler files: port (portasm.s) and startup (coldreset.asm, startup_PE0.asm, startup_PEn.asm).
; Keep these values the same as in memory_regions.h.

; Select the PEn that run FreeRTOS: 1 = used, 0 = not used (same values as in memory_regions.h).
; PE0 always runs FreeRTOS.
PE1_USED                  .set 0x1

; Number of PEn running FreeRTOS: PE0 and the PEn selected above (same value as in memory_regions.h).
configNUMBER_OF_CORES     .set (1 + PE1_USED)

; FPU and FXU (RH850/U2Cx has no FXU, see memory_regions.h).
configENABLE_FPU          .set 0x1
configENABLE_FXU          .set 0x0

; MPU with the MPU wrapper selected by configUSE_MPU_WRAPPERS_V1: 0 = V2, 1 = V1.
configENABLE_MPU          .set 0x1
configUSE_MPU_WRAPPERS_V1 .set 0x0
