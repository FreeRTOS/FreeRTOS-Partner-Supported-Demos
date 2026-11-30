# RH850 U2Bx FreeRTOS Partner Supported Demo with GHS Compiler

## Introduction
This directory contains demo project for Renesas RH850 U2B6 using the GHS compiler.<br />
This example implements the standard test demos detailed in following link: [RTOS Third Party Demo](https://github.com/FreeRTOS/FreeRTOS/blob/main/FreeRTOS/Demo/ThirdParty/Template/README.md).

## How to build and run the demo project
   1. The `FreeRTOS.bat` script builds the demo (clean and build) and generates the output file. It needs no argument.<br />
      Set the environment variable `COMPILER_INSTALL_DIR` to the directory of the GHS compiler (`FreeRTOS.bat` uses `C:\ghs_rh850\comp_202514` when it is not set), and `GNUMAKE` to the directory of `make.exe` (otherwise the `make` of the PATH is used).<br />
      Use the output file **obj\ghs\App_FreeRTOS.out** to start debugging in the GHS MULTI IDE.

   2. Select test case you want to run by changing definition `configSTART_<Test_Name>_TESTS` in `freertos_config\FreeRTOSConfig.h` macros to `0` or ` 1` as needed.<br />
      Add breakpoint at line `vTaskSuspend( NULL );` in `prvCheckTask` function of file `TestRunner.c` to check the result.<br />
      Please check the results in the "I/O" tab.<br />
      ![IO Result](../Image/IO_Result.png)

## Linker configuration (linker/U2Bx_FreeRTOS.ld)
   - `linker/memory_regions.ld` gives the start address and the length of each memory area of RH850/U2B6. `linker/U2Bx_FreeRTOS.ld` includes it: the linker runs the C preprocessor on the linker files (`--preprocess_linker_directive`).
   - Code Flash: the reset entry of all PEs at 0x0000 (`RESET`), then the exception table and the interrupt table of PE0, PE1 and PE2 (`ex_entry_PE0`, `.inttable_PE0`, `ex_entry_PE1`, `.inttable_PE1`, `ex_entry_PE2`, `.inttable_PE2`), all 512-byte aligned, then the program code and the constant data.
   - Local RAM of each PE: system stack of the PE, also used as its interrupt stack.
   - Cluster RAM 0: the spinlock word of the port at the start (`.mev_address`, 4 bytes), then data and bss (with the FreeRTOS heap).

## Port configuration
   - `freertos_config/memory_regions.h` defines `PE1_USED`, `PE2_USED`, `configNUMBER_OF_CORES`, `configENABLE_FPU`, `configENABLE_FXU`, `configENABLE_MPU` and `configUSE_MPU_WRAPPERS_V1`. `FreeRTOSConfigMultiCore.h` includes it. The GHS assembler runs the C preprocessor: the port assembler file `portasm.850` and the startup files (`coldreset.850`, `startup_PE0.850`, `startup_PEn.850`) include it too.
   - Only CPU0 (PE0) of RH850/U2B6 has an FXU, as described in the RH850/U2B Group User's Manual: Hardware. `configENABLE_FXU` is set to 1, and the port saves and restores FXSR and FXXP only when PSW.CU1 is set. A task using the FXU must run on PE0.
   - `main()`, `main_PE1()` and `main_PE2()` call `vPortSetSCBTable()` before the scheduler starts on the PE: the port uses the SYSCALL instruction to yield and to start the scheduler.
   - RTOS tick: OSTM0 (`configOSTM0_*_ADDRESS`), `configTIMER_CLOCK_HZ` = 20 MHz.

## Start-up of the PEs
`startup/coldreset.850` is the reset entry of all PEs. PE0 clears the RAM (`startup_PE0.850`), the GHS library initializes the C runtime, then `main()` starts PE1 and PE2 (`vStartPEn()`, `coldreset.850`). `main_PE1()` and `main_PE2()` set the inter-processor interrupt of their PE (`vPortSetupEIC1()`, `vPortEIC1()`) and wait for the interrupt that PE0 sends in `xPortStartScheduler()`.
`vStartPEn()` waits 100 us before the start of each PEn: the start-ups of two CPUs must be at least 100 us apart.

## Note
   1. The configuration `configRUN_MULTIPLE_PRIORITIES` must be set to `0` to PASS the following test cases:<br />
    - `configSTART_GENERIC_QUEUE_TESTS` = `1`<br />
    - `configSTART_PEEK_QUEUE_TESTS` = `1`<br />
    - `configSTART_RECURSIVE_MUTEX_TESTS` = `1`<br />
    - `configSTART_EVENT_GROUP_TESTS` = `1`<br />
    - `configSTART_INTERRUPT_SEMAPHORE_TESTS` = `1`<br />
    - `configSTART_BLOCK_TIME_TESTS` = `1`<br />
    - `configSTART_TIMER_TESTS` = `1`

   2. For more information on setting up the vector table and configuring the interrupt vector method, disabling the FPU Unit when not in use, and configuring interrupts, please refer to the [README.md](https://github.com/FreeRTOS/FreeRTOS-Kernel-Partner-Supported-Ports/blob/main/GHS/U2x/README.md) file included with the Port files.<br />
      It provides helpful background information on system initialization and hardware-specific settings.
