# RH850 U2Cx FreeRTOS MPU SMP Demo with IAR Compiler

## Introduction
FreeRTOS MPU demo (MPU wrapper V2) for RH850/U2C4 and U2C8 (RH850G4KH), IAR C/C++ compiler for RH850, SMP on PE0 and
PE1 (`configNUMBER_OF_CORES = 2`). It runs the MPU tests below on PE0 and PE1, with the start-up of PE1 and the
inter-processor interrupts of the port. It uses the RH850 U2x port (port folder
`FreeRTOS/Source/portable/ThirdParty/Partner-Supported-Ports/IAR/U2x`).

| Task     | Mode       | PE | What it does |
|----------|------------|----|--------------|
| RWAccess | User       | Moves PE0 <-> PE1 every second | Writes to `ulSharedMemory`, and writes to the privileged RAM (expected MDP) in every loop |
| ROAccess | User       | PE0 | Runs the tests of the ROAccess table below every 100 ms |
| Abnormal | User       | PE1 | Makes the accesses of the Abnormal table below every 100 ms and checks the MPU exception registers |
| Check    | Supervisor | PE0 | Verifies the results once a second, prints them, and moves the RWAccess task to the next PE with `vTaskCoreAffinitySet()` |

Tests of the ROAccess task:

| Test | Expected result |
|------|-----------------|
| Read of `ulSharedMemory` | Allowed |
| Write to `ulSharedMemory` | MDP exception |
| Read of the privileged RAM | MDP exception, the read returns no data |
| Write to the privileged RAM | MDP exception, the privileged data is not changed |
| Call of a function of the privileged flash | MIP exception |
| System calls of the MPU wrappers (`xTaskGetTickCount`, `vTaskDelay`) | Allowed |

Tests of the Abnormal task, with the expected MPU exception registers
(refer to the RH850/U2C User's Manual: Hardware for the FEIC, MEA and MEI fields):

| Test | FEIC | FEPC | MEA | MEI (LEN, REG, DS, U, ITYPE, RW) |
|------|------|------|-----|----------------------------------|
| `st.b r7` to `ulSharedMemory + 1` (read-only) | `00020091H` (UW, MDP) | `st.b` | `ulSharedMemory + 1` | `40070003H` (4, r7, byte, 0, 1, write) |
| `st.h r7` to `ulSharedMemory + 2` (read-only) | `00020091H` (UW, MDP) | `st.h` | `ulSharedMemory + 2` | `40070203H` (4, r7, half-word, 0, 1, write) |
| `st.w r7` to `ulSharedMemory + 4` (read-only) | `00020091H` (UW, MDP) | `st.w` | `ulSharedMemory + 4` | `40070403H` (4, r7, word, 0, 1, write) |
| Call of `ulDataCode` (read/write, execute never) | `00040090H` (UX, MIP) | `ulDataCode` | `ulDataCode` (PC) | Not updated by MIP |
| `ld.w r10` from `MSR_OSTM` (peripheral, no region) | `00010091H` (UR, MDP) | `ld.w` | `0xFF981180` | `400A0402H` (4, r10, word, 0, 1, read) |

Before each access, the task tells the fault handler (`src/mpu_demo.c`) which fault it expects. The MIP/MDP entry
(`startup/startup_PE0.s`, EBASE + 0x90) saves the scratch registers of the IAR calling convention on the fault stack
of the PE, loads the GP and TP values of the startup code and calls `ulMPUFaultHandler()`, which identifies the
faulting task, checks the exception code (FEIC bits 15-0), FEPC and MEA, records FEIC, FEPC, MEA and MEI, counts the
expected fault and returns the address to resume at. The accesses are the instructions of `src/mpu_probes.s`, so the
handler knows their address and length. An unexpected fault is recorded in `ulMPUUnexpectedFault*` and halts in
`_vMPUFaultEntry_Halt`.

The Check task prints `PASS` when the tests above pass, every PE has handled expected MPU faults and, after the
RWAccess task has visited every PE, the RWAccess task has raised its fault on every PE.

The Check task is pinned to PE0: it prints with RLIN30, whose transmit interrupt is bound to PE0
(`drivers/Config_UART0.c`).

## SMP and MPU
- The MPU of each PE is local. Each PE clears its MPU at reset (`coldreset.s`), and the port enables the MPU and
  configures its regions on each PE when the first task starts there (`vPortSetupMPU`).
- `main()` and `main_PE1()` call `vPortSetSCBTable()` before the scheduler starts on their PE: the port uses the
  SYSCALL instruction to yield, to start the scheduler and for the system calls.
- The MIP/MDP vector of each PE (`EBASE + 0x90`, `startup_PE0.s` and `startup_PEn.s`) jumps to
  `_vMPUFaultEntry_PEn` (`startup_PE0.s`), which uses the fault stack of that PE (`ulMPUFaultStack[ PEID ]`), so that
  faults on both PEs at the same time do not share a stack. `ulMPUFaultHandler()` identifies the faulting task with
  `xTaskGetCurrentTaskHandleForCore( PEID )`.
- The tasks are created with `xTaskCreateRestrictedStaticAffinitySet()` and `xTaskCreateAffinitySet()` (kernel API,
  not MPU wrappers). The kernel handle of a statically created task is its task buffer, which the demo uses for
  `vTaskCoreAffinitySet()` and in the fault handler.
- The vectors and interrupt tables of both PEs are in the privileged flash.
- `configIDLE_SHOULD_YIELD` = 0: with 1, the idle tasks keep the other PEn busy and the tick can be delayed.

Start-up of PE1: PE0 initializes the RAM and the C runtime, then starts PE1 (`vStartPEn`). `main_PE1()` waits for the
inter-processor interrupt that PE0 sends in `xPortStartScheduler()`. `vStartPEn` waits 100 us before the start of each
PEn: the start-ups of two CPUs must be at least 100 us apart.

## How to confirm the result
UART (Tera Term: TX pin P20_1, 115200 baud, 8N1). After about 1 s:
```
MPU demo: start, 2 PE(s)
MPU abnormal 1 st.b r7 to read-only   : FEIC 00020091 (code 091 UW) ... OK
...
MPU demo: PASS loops 10 faults RO-write 10 priv-read 10 priv-write 10 priv-exec 10 errors 0 | abnormal loops 10 faults 50 errors 0 | RW loops 100 errors 0 migrations 0 | PE0 faults 140 RW 100 PE1 faults 50 RW 0
```
Every line must show `PASS`: from the first check, PE0 (ROAccess, RWAccess) and PE1 (Abnormal) have handled faults,
and from the fourth check (the RWAccess task has visited every PE) the `RW` count of every PE is not 0.

Debugger (C-SPY Watch), the same result without UART:

| Variable | Expected |
|----------|----------|
| `pcMPUDemoStatus` | `"PASS"` (`"Running"` before the first check, `"FAIL"` on an error) |
| `ulMPUDemoChecks` | Increases once a second |
| `xROTaskStatus.ulErrors`, `xAbnormalStatus.ulErrors` | 0 |
| `xROTaskStatus.ulFaults[1..4]`, `xAbnormalStatus.ulFaults[1..5]` | Increase, not less than the `ulLoops` of the task |
| `xAbnormalStatus.ulRegisters[1..5]` | FEIC, FEPC, MEA, MEI of the table above |
| `ulMPUUnexpectedFaultFEPC` | 0. Otherwise the CPU stops in `_vMPUFaultEntry_Halt`: `ulMPUUnexpectedFaultFEPC`, `FEIC`, `MEA`, `MEI` and `Core` describe the fault |
| `ulMPUUnexpectedFaultCore` | PE of an unexpected fault (the CPU of that PE stops in `_vMPUFaultEntry_Halt`) |
| `ulMPUFaultsPerCore[0..1]` | Increase on every PE |
| `xRWTaskStatus.ulFaultsPerCore[0..1]` | Increase on every PE once the RWAccess task has visited it |
| `xRWTaskStatus.ulErrors` | 0 |

## How to build and run the Demo Project
Open `U2C8_FreeRTOS_port.eww` with IAR Embedded Workbench for RH850 V3.20.2 or later, build it (**Project->Rebuild
All**, configuration Debug), then download and run it with C-SPY and the E2 emulator (device R7F702600A, RH850/U2C8).

Project settings:
- Source files: `src/main0.c` (`main()` calls `vStartMPUDemo()`), `src/mpu_demo.c`, `src/mpu_probes.s`,
  `startup/coldreset.s`, `startup/startup_PE0.s`, `startup/startup_PEn.s`, `drivers/Config_UART0.c`, the files of the
  port folder, the kernel sources, `portable/Common/mpu_wrappers_v2.c` and `portable/MemMang/heap_4.c`.
- Configuration: `freertos_config/FreeRTOSConfig.h` (with the MPU settings) and `freertos_config/memory_regions.h`.
- Linker configuration file `linker/U2Cx_FreeRTOS_MPU.icf`.

`freertos_config/memory_regions.h`: `PE1_USED` = 1, `configENABLE_FXU` = 0, `configENABLE_MPU` = 1.

## Linker configuration (linker/U2Cx_FreeRTOS_MPU.icf)
`linker/memory_regions.icf` defines the start address and the length of each memory area of the RH850/U2C8.
The MPU regions of the port are at fixed addresses:

| Region | Addresses | Contents |
|--------|-----------|----------|
| Privileged flash | 0x00000000 - 0x0001FFFF | RESET, ex_entry_PE0, ex_entry_PE1, .inttable_PE0, .inttable_PE1, privileged_functions, initial values of privileged_data |
| System calls | 0x00020000 - 0x00021FFF | freertos_system_calls (start of the unprivileged flash) |
| Unprivileged flash | 0x00020000 - end of the Code Flash | freertos_system_calls, application code, constants |
| Privileged RAM | 0xFE000000 - 0xFE01FFFF | .mev_address (spinlock word of the SMP port), privileged_data |
| Cluster RAM 0 | 0xFE020000 - | data and bss of the application |
| Local RAM CPU0, CPU1 | 0xFDC00000 -, 0xFDA00000 - | .stack, .stack_pe1 (stack of main() and main_PE1(), interrupt stack of each PE) |

## Status
Built with IAR Embedded Workbench for RH850 V3.20.2 (command line iarbuild): no errors, no warnings. Validated
on the RH850/U2C8 board: all tests pass, the RWAccess task raises its fault on PE0 and PE1.
