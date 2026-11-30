/*
 * Copyright (C) 2026 Renesas Electronics Corporation.
 *
 * SPDX-License-Identifier: MIT
 */

/*
 * Configuration of the RH850 port: FreeRTOSConfig.h includes this file.
 *
 * The GHS assembler runs the C preprocessor, so the port assembler file (portasm.850) and the startup files
 * (coldreset.850, startup_PE0.850, startup_PEn.850) also include this file and read the same settings.
 * Use only preprocessor directives in this file.
 */

#ifndef MEMORY_REGIONS_H
#define MEMORY_REGIONS_H

/*
 * PEn running FreeRTOS: the single-core demo runs FreeRTOS on PE0 only.
 * Keep PE1_USED and PE2_USED at 0.
 */
#define PE1_USED                     0
#define PE2_USED                     0

/* Number of PEn running FreeRTOS: PE0 only. */
#define configNUMBER_OF_CORES        ( 1 + PE1_USED + PE2_USED )

/*
 * FPU and FXU.
 * Every PE has an FPU.
 * On RH850/U2B6, only CPU0 (PE0) has an FXU, as described in the RH850/U2B Group User's Manual: Hardware, and PSW.CU1 is fixed to 0 on PE1 and PE2.
 * With configENABLE_FXU = 1, every task context has room for FXSR and FXXP, and a task can move between the PEn.
 * The port saves and restores FXSR and FXXP only on PE0, where PSW.CU1 is set.
 * A task using the FXU must run on PE0 (vTaskCoreAffinitySet()).
 */
#define configENABLE_FPU             1
#define configENABLE_FXU             1

/*
 * MPU with the MPU wrapper V2 or V1.
 * The startup files, the linker file and mpu_demo.c of the demo are made for the MPU, and FreeRTOS.mak builds
 * the files of both MPU wrappers (mpu_wrappers.c, mpu_wrappers_v2.c, mpu_wrappers_v2_asm.c).
 * Keep configENABLE_MPU at 1.
 * Select the MPU wrapper with configUSE_MPU_WRAPPERS_V1:
 *   0: MPU wrapper V2.
 *   1: MPU wrapper V1.
 */
#define configENABLE_MPU             1
#define configUSE_MPU_WRAPPERS_V1    0

#endif /* MEMORY_REGIONS_H */
