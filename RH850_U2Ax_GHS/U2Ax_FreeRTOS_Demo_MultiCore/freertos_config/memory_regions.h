/*
 * Copyright (C) 2026 Renesas Electronics Corporation.
 *
 * SPDX-License-Identifier: MIT
 */

/*
 * Configuration of the RH850 port: FreeRTOSConfigMultiCore.h includes this file.
 *
 * The GHS assembler runs the C preprocessor, so the port assembler file (portasm.850) and the startup files
 * (coldreset.850, startup_PE0.850, startup_PEn.850) also include this file and read the same settings.
 * Use only preprocessor directives in this file.
 */

#ifndef MEMORY_REGIONS_H
#define MEMORY_REGIONS_H

/*
 * Select the PEn that run FreeRTOS: 1 = used, 0 = not used.
 * PE0 always runs FreeRTOS and starts the scheduler.
 */
#define PE1_USED                     1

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
 * No MPU.
 * The startup files and the linker file of the demo have no MPU support.
 * Keep configENABLE_MPU at 0.
 */
#define configENABLE_MPU             0
#define configUSE_MPU_WRAPPERS_V1    0

#endif /* MEMORY_REGIONS_H */
