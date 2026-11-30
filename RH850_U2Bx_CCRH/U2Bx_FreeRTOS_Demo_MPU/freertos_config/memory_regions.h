/*
 * Copyright (C) 2026 Renesas Electronics Corporation.
 *
 * SPDX-License-Identifier: MIT
 */

/*
 * Configuration of the RH850 port: FreeRTOSConfig.h includes this file.
 *
 * The CC-RH assembler cannot read C header files, so the port assembler file (portasm.s)
 * and the startup files (coldreset.asm, startup_PE0.asm, startup_PEn.asm)
 * read the same settings from memory_regions.inc.
 * Keep the values of both files the same.
 */

#ifndef MEMORY_REGIONS_H
#define MEMORY_REGIONS_H

/*
 * Select the PEn that run FreeRTOS: 1 = used, 0 = not used.
 * PE0 always runs FreeRTOS and starts the scheduler.
 * Use the PEn in order from PE0: PE2 can be used only when PE1 is used.
 * Set the same selection in memory_regions.inc.
 */
#define PE1_USED                     0
#define PE2_USED                     0

/* Number of PEn running FreeRTOS: PE0 and the PEn selected above. */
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
 * The startup files, the linker section settings (-start) and mpu_demo.c of the demo are made for the MPU, and the
 * project builds the files of both MPU wrappers (mpu_wrappers.c, mpu_wrappers_v2.c, mpu_wrappers_v2_asm.c).
 * Keep configENABLE_MPU at 1, also in memory_regions.inc.
 * Select the MPU wrapper with configUSE_MPU_WRAPPERS_V1, also in memory_regions.inc:
 *   0: MPU wrapper V2.
 *   1: MPU wrapper V1.
 */
#define configENABLE_MPU             1
#define configUSE_MPU_WRAPPERS_V1    0

#endif /* MEMORY_REGIONS_H */
