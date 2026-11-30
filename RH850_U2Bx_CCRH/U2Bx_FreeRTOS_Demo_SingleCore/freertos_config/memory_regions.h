/*
 * Copyright (C) 2026 Renesas Electronics Corporation.
 *
 * SPDX-License-Identifier: MIT
 */

/*
 * Configuration of the RH850 port: FreeRTOSConfigSingleCore.h includes this file.
 *
 * The CC-RH assembler cannot read C header files, so the port assembler file (portasm.s)
 * and the startup files (coldreset.asm, startup_PE0.asm, startup_PEn.asm)
 * read the same settings from memory_regions.inc.
 * Keep the values of both files the same.
 */

#ifndef MEMORY_REGIONS_H
#define MEMORY_REGIONS_H

/*
 * PEn running FreeRTOS: the single-core demo runs FreeRTOS on PE0 only.
 * Keep PE1_USED and PE2_USED at 0, also in memory_regions.inc.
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
 * No MPU.
 * The startup files and the linker section settings (-start) of the demo have no MPU support.
 * Keep configENABLE_MPU at 0, also in memory_regions.inc.
 */
#define configENABLE_MPU             0
#define configUSE_MPU_WRAPPERS_V1    0

#endif /* MEMORY_REGIONS_H */
