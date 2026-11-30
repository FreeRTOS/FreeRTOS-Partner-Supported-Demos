# RH850 U2Bx FreeRTOS Partner Supported Demo with CC-RH Compiler

## Introduction
This directory contains demo project for Renesas RH850 U2B6 using the CC-RH compiler.<br />
This example implements the standard test demos detailed in following link: [RTOS Third Party Demo](https://github.com/FreeRTOS/FreeRTOS/blob/main/FreeRTOS/Demo/ThirdParty/Template/README.md).

## IDE
- [CS+ support RH850 family](https://www.renesas.com/en/software-tool/cs#downloads).<br />
  More guidelines for building and running the CC-RH compiler can be found in the [C Compiler Package for RH850 Family](https://www.renesas.com/en/software-tool/c-compiler-package-rh850-family-cc-rh).

## How to build and run the Demo Project
   1. Open CS+ (File *.mtpj) and import this project **File->Open**.<br />
      Select test case you want to run by changing definition `configSTART_<Test_Name>_TESTS` in `freertos_config\FreeRTOSConfig.h` macros to `0` or ` 1` as needed.<br />

      Monitoring results via Tera Term (Using UART Interface).<br />
      Please download Tera Term from the following link [Tera Term Official Website](https://teratermproject.github.io/index-en.html).<br />

      1.1. Configure Tera Term transmit options.<br />
      ![Tera Term Setting](../Image/Tera_Term_Setting.png)

      1.2. Set up the Tera Term connection.<br />
      Choose the appropriate COM port.<br />
      ![Tera Term Connection](../Image/Tera_Term_Connection.png)

      1.3. View results in Tera Term terminal.<br />
      The output from the device will be displayed in the terminal window.<br />
      ![Tera Term Result](../Image/Tera_Term_Result.png)

      The UART configuration:<br />
    - The UART TX pin of RH850/U2B6: P02_6 (RLIN30) connects to the UART RX pin of USB UART<br />
    - Baudrate: 115200<br />
    - Data bit: 8<br />
    - Stop bit: 1<br />
    - Parity: None

## Linker Script
Add below linker script to your linker section.
```c
RESET,STARTUP_CODE_PE0,STARTUP_CODE_PEn,STARTUP_CODE/00000000,ex_entry_PE0/00001000,ex_entry_PE1/00001400,ex_entry_PE2/00001800,.const,.INIT_BSEC.const,.INIT_DSEC.const,.data,.text/00004000,.inttable_PE0.const/00040000,.inttable_PE1.const/00041000,.inttable_PE2.const/00042000,.stack.bss/FDC00000,.stack_pe1.bss/FDA00000,.stack_pe2.bss/FD800000,.data.R,.bss,.mev_address.bss/FE000000
```

![Linker Section](../Image/Linker.png)

## Port configuration
   - `freertos_config/memory_regions.h` defines `PE1_USED`, `PE2_USED`, `configNUMBER_OF_CORES`, `configENABLE_FPU`, `configENABLE_FXU`, `configENABLE_MPU` and `configUSE_MPU_WRAPPERS_V1`. `FreeRTOSConfigMultiCore.h` includes it.
   - The CC-RH assembler cannot read a C header: `freertos_config/memory_regions.inc` sets the same values for the port assembler file `portasm.s` and the startup files `coldreset.asm`, `startup_PE0.asm` and `startup_PEn.asm` (`freertos_config` is an include path of the assembler). Keep both files consistent.
   - Only CPU0 (PE0) of RH850/U2B6 has an FXU (refer to the RH850/U2B User's Manual: Hardware): `configENABLE_FXU` = 1, and the port saves and restores FXSR and FXXP only when PSW.CU1 is set. A task that uses the FXU must run on PE0.
   - `main()`, `main_PE1()` and `main_PE2()` call `vPortSetSCBTable()` before the scheduler starts on the PE: the port uses the SYSCALL instruction to yield and to start the scheduler.

## Note
   1. The configuration `configRUN_MULTIPLE_PRIORITIES` must be set to `0` to PASS the following test cases:<br />
    - `configSTART_GENERIC_QUEUE_TESTS` = `1`<br />
    - `configSTART_PEEK_QUEUE_TESTS` = `1`<br />
    - `configSTART_RECURSIVE_MUTEX_TESTS` = `1`<br />
    - `configSTART_EVENT_GROUP_TESTS` = `1`<br />
    - `configSTART_INTERRUPT_SEMAPHORE_TESTS` = `1`<br />
    - `configSTART_BLOCK_TIME_TESTS` = `1`<br />
    - `configSTART_TIMER_TESTS` = `1`

   2. For more information on setting up the vector table and configuring the interrupt vector method, disabling the FPU/FXU Units when not in use, and configuring interrupts, please refer to the [README.md](https://github.com/FreeRTOS/FreeRTOS-Kernel-Partner-Supported-Ports/blob/main/CCRH/U2x/README.md) file included with the Port files.<br />
      It provides helpful background information on system initialization and hardware-specific settings.

   3. The Check task (`src/TestRunner.c`) prints the results with RLIN30, and it runs on PE0 only (`configUSE_CORE_AFFINITY` = `1`):<br />
      after reset, the peripheral guard of RLIN30 (PBG51 channel 11) allows write accesses with SPID 0 (PE0) only.

   4. `drivers/nanoprintf.h` is nanoprintf version 0.6.0, taken from the official repository [github.com/charlesnicholson/nanoprintf](https://github.com/charlesnicholson/nanoprintf).<br />
      The CC-RH library does not provide `vsnprintf()`: `R_Config_UART0_Printf()` (`drivers/Config_UART0.c`) uses `npf_vsnprintf()` through `VSNPRINTF()` of `device/compiler_support.h` to keep the text inside the transmit buffer.
