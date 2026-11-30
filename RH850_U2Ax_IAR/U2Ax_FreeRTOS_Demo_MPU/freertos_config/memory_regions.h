/*
 * Copyright (C) 2026 Renesas Electronics Corporation.
 *
 * SPDX-License-Identifier: MIT
 */

/*
 * Configuration of the RH850 port: FreeRTOSConfig.h includes this file.
 *
 * The IAR assembler runs the C preprocessor, so the port assembler files (portasm.S, mpu_wrappers_v2_asm.S)
 * and the startup files (coldreset.s, startup_PE0.s, startup_PEn.s) also include this file and read the same
 * settings. Use only preprocessor directives in this file.
 */

#ifndef MEMORY_REGIONS_H
#define MEMORY_REGIONS_H

/*
 * Select the PEn that run FreeRTOS: 1 = used, 0 = not used.
 * PE0 always runs FreeRTOS and starts the scheduler.
 */
#define PE1_USED                     0

/* Number of PEn running FreeRTOS: PE0 and the PEn selected above. */
#define configNUMBER_OF_CORES        ( 1 + PE1_USED )

/*
 * FPU and FXU.
 * Every PE has an FPU.
 * RH850/U2Ax has no FXU, as described in the RH850/U2A-EVA Group User's Manual: Hardware.
 */
#define configENABLE_FPU             1
#define configENABLE_FXU             0

/*
 * MPU with the MPU wrapper V2 or V1.
 * The startup files, the linker file and mpu_demo.c of the demo are made for the MPU, and the project builds the
 * files of both MPU wrappers (mpu_wrappers.c, mpu_wrappers_v2.c, mpu_wrappers_v2_asm.S).
 * Keep configENABLE_MPU at 1.
 * Select the MPU wrapper with configUSE_MPU_WRAPPERS_V1:
 *   0: MPU wrapper V2.
 *   1: MPU wrapper V1.
 */
#define configENABLE_MPU             1
#define configUSE_MPU_WRAPPERS_V1    0

#endif /* MEMORY_REGIONS_H */
