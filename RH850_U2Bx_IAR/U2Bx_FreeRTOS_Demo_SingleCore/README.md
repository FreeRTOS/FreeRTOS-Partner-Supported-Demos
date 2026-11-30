# RH850 U2Bx FreeRTOS Partner Supported Demo with IAR Compiler

## Introduction
This directory contains the single core demo project for Renesas RH850/U2B6 (device R7F70255X) using the IAR C/C++ compiler for RH850.<br />
FreeRTOS runs on PE0.<br />
This example implements the standard test demos detailed in following link: [RTOS Third Party Demo](https://github.com/FreeRTOS/FreeRTOS/blob/main/FreeRTOS/Demo/ThirdParty/Template/README.md).<br />
It uses the RH850 U2x port (port folder `FreeRTOS/Source/portable/ThirdParty/Partner-Supported-Ports/IAR/U2x`: `port.c`, `portmacro.h`, `portasm.S`).

## IDE
- [IAR Embedded Workbench for RH850](https://www.iar.com/embedded-development-tools/iar-embedded-workbench) V3.20.2 or later.

## How to build and run the Demo Project
   1. Open `U2B6_FreeRTOS_port.eww` with IAR Embedded Workbench for RH850, build (**Project->Rebuild All**, configuration Debug), then download and run the program with C-SPY and the E2 emulator.<br />
      Select test case you want to run by changing definition `configSTART_<Test_Name>_TESTS` in `freertos_config\FreeRTOSConfig.h` macros to `0` or `1` as needed.

   2. Monitor the results via Tera Term (UART interface): download Tera Term from the [Tera Term Official Website](https://teratermproject.github.io/index-en.html), select the COM port of the USB UART with the settings below, and view the output of the device in the terminal window.<br />
      The UART configuration:<br />
    - The UART TX pin of RH850/U2B6: P02_6 (RLIN30) connects to the UART RX pin of USB UART<br />
    - Baudrate: 115200<br />
    - Data bit: 8<br />
    - Stop bit: 1<br />
    - Parity: None

## Linker configuration (linker/U2Bx_FreeRTOS.icf)
`linker/memory_regions.icf` defines the start address and the length of each memory area of the RH850/U2B6.

| Area | Start address | Contents |
|------|---------------|----------|
| Code Flash | 0x00000000 | RESET, then the exception tables (`ex_entry_PE0`) and the interrupt tables (`.inttable_PE0`, 512-byte aligned), code and constants |
| Cluster RAM 0 | 0xFE000000 | `.mev_address` (spinlock word of the port, 4 bytes), then data, bss and the FreeRTOS heap |
| Local RAM CPU0 | 0xFDC00000 | `.stack` (stack of `main()` and interrupt stack of PE0) |

The interrupt table of PE0 (`g_vector_table_PE0` in `src/main0.c`, INTBP of PE0) has the RTOS tick (OSTM0, INTOSTM0TINT, EIINT360) and the RLIN30 transmit interrupt.

## Port configuration
   - `freertos_config/memory_regions.h` defines `PE1_USED`, `PE2_USED`, `configNUMBER_OF_CORES`, `configENABLE_FPU`, `configENABLE_FXU`, `configENABLE_MPU` and `configUSE_MPU_WRAPPERS_V1`. `FreeRTOSConfigSingleCore.h` includes it. The IAR assembler runs the C preprocessor: the port assembler file `portasm.S` and the startup files (`coldreset.s`, `startup_PE0.s`, `startup_PEn.s`) include it too.
   - Only CPU0 (PE0) of RH850/U2B6 has an FXU (refer to the RH850/U2B User's Manual: Hardware): `configENABLE_FXU` = 1, and the port saves and restores FXSR and FXXP only when PSW.CU1 is set. A task that uses the FXU must run on PE0.
   - `main()` calls `vPortSetSCBTable()` before the scheduler starts on the PE: the port uses the SYSCALL instruction to yield and to start the scheduler.
   - RTOS tick: OSTM0 (`configOSTM0_*_ADDRESS`), `configTIMER_CLOCK_HZ` = 20 MHz.

## Note
   1. C-SPY with the E2: set **Peripherals in debug** to **Running** (C-SPY driver menu, Hardware Setup).<br />
      With **Stopped**, OSTM0 and RLIN30 of the U2B do not run during the debug session (no tick, no UART output).

   2. For more information on setting up the vector table and configuring the interrupt vector method, the FPU/FXU settings, and configuring interrupts, please refer to the [README.md](https://github.com/FreeRTOS/FreeRTOS-Kernel-Partner-Supported-Ports/blob/main/IAR/U2x/README.md) file included with the Port files.<br />
      It provides helpful background information on system initialization and hardware-specific settings.

## Status
Built with IAR Embedded Workbench for RH850 V3.20.2 (command line iarbuild): no errors, no warnings.<br />
Validated on an RH850/U2B10 board (the project uses the U2B6 settings, a subset of U2B10): all tests pass.
