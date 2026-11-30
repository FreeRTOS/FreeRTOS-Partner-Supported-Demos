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

## Port configuration
   - `freertos_config/memory_regions.h` defines `PE1_USED`, `PE2_USED`, `configNUMBER_OF_CORES`, `configENABLE_FPU`, `configENABLE_FXU`, `configENABLE_MPU` and `configUSE_MPU_WRAPPERS_V1`. `FreeRTOSConfigSingleCore.h` includes it. The GHS assembler runs the C preprocessor: the port assembler file `portasm.850` and the startup files (`coldreset.850`, `startup_PE0.850`, `startup_PEn.850`) include it too.
   - `main()` calls `vPortSetSCBTable()` before the scheduler starts on the PE: the port uses the SYSCALL instruction to yield and to start the scheduler.

## Note
   1. For more information on setting up the vector table and configuring the interrupt vector method, disabling the FPU Unit when not in use, and configuring interrupts, please refer to the [README.md](https://github.com/FreeRTOS/FreeRTOS-Kernel-Partner-Supported-Ports/blob/main/GHS/U2x/README.md) file included with the Port files.<br />
      It provides helpful background information on system initialization and hardware-specific settings.
