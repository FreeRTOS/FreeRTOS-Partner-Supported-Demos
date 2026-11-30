# RH850 U2Bx FreeRTOS MPU Demo with IAR Compiler

## Introduction
FreeRTOS MPU demo (MPU wrapper V2) for RH850/U2Bx (RH850G4MH), IAR C/C++ compiler for RH850, single core (PE0).
It uses the RH850 U2x port (port folder `FreeRTOS/Source/portable/ThirdParty/Partner-Supported-Ports/IAR/U2x`:
`port.c`, `portmacro.h`, `portasm.S`, `mpu_wrappers_v2_asm.S`) and `portable/Common/mpu_wrappers_v2.c` of the kernel.

The demo checks the MPU regions of the tasks and the protection of the kernel.

| Task     | Mode       | What it does |
|----------|------------|--------------|
| RWAccess | User       | Has read/write access to `ulSharedMemory` and writes to it |
| ROAccess | User       | Has read-only access to `ulSharedMemory`. Runs the tests below every 100 ms |
| Abnormal | User       | Makes accesses that the MPU must reject and checks the MPU exception registers. Every 100 ms |
| Check    | Supervisor | Verifies the results once a second and prints them with `configPRINTF()` (UART) |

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
(refer to the RH850/U2B User's Manual: Hardware for the FEIC and MEI fields):

| Test | FEIC | FEPC | MEA | MEI (LEN, REG, DS, U, ITYPE, RW) |
|------|------|------|-----|----------------------------------|
| `st.b r7` to `ulSharedMemory + 1` (read-only) | `00020091H` (UW, MDP) | `st.b` | `ulSharedMemory + 1` | `40070003H` (4, r7, byte, 0, 1, write) |
| `st.h r7` to `ulSharedMemory + 2` (read-only) | `00020091H` (UW, MDP) | `st.h` | `ulSharedMemory + 2` | `40070203H` (4, r7, half-word, 0, 1, write) |
| `st.w r7` to `ulSharedMemory + 4` (read-only) | `00020091H` (UW, MDP) | `st.w` | `ulSharedMemory + 4` | `40070403H` (4, r7, word, 0, 1, write) |
| Call of `ulDataCode` (read/write, execute never) | `00040090H` (UX, MIP) | `ulDataCode` | `ulDataCode` (PC) | Not updated by MIP |
| `ld.w r10` from `MSR_OSTM` (peripheral, no region) | `00010091H` (UR, MDP) | `ld.w` | `0xFF981180` | `400A0402H` (4, r10, word, 0, 1, read) |

The RH850/U2B CPU may report 99H/98H instead of 91H/90H for an MDP/MIP of a User mode access; the demo accepts both
(`mpuFEIC_NORMALIZE`).

Before each access, the task tells the fault handler (`src/mpu_demo.c`) which fault it expects. The MIP/MDP entry
(`startup/startup_PE0.s`, EBASE + 0x90) saves the scratch registers of the IAR calling convention on the fault stack
of the PE, loads the GP and TP values of the startup code and calls `ulMPUFaultHandler()`, which identifies the
faulting task, checks the exception code (FEIC bits 15-0), FEPC and MEA, records FEIC, FEPC, MEA and MEI, counts the
expected fault and returns the address to resume at. The accesses are the instructions of `src/mpu_probes.s`, so the
handler knows their address and length. An unexpected fault is recorded in `ulMPUUnexpectedFault*` and halts in
`_vMPUFaultEntry_Halt`.

Notes:
- The output is sent to the UART (RLIN30, `drivers/Config_UART0.c`). The Check task prints the start message, because
  the UART driver needs its transmit interrupt.
- A direct SYSCALL of a User mode task outside the `freertos_system_calls` section is not tested: the port checks
  the address of the SYSCALL instruction and rejects the system call.

## How to confirm the result
UART (Tera Term: TX pin P02_6, 115200 baud, 8 data bits, 1 stop bit, no parity). After about 1 s:
```
MPU demo: start, 1 PE(s)
MPU abnormal 1 st.b r7 to read-only   : FEIC 00020099 (code 099 UW) FEPC 000xxxxx MEA fe02xxxx MEI 40070003 (LEN 4 REG r7 DS 0 U 0 ITYPE 1 write) OK
...
MPU abnormal 5 ld.w r10 from peripheral: FEIC 00010099 (code 099 UR) FEPC 000xxxxx MEA ff981180 MEI 400a0402 (LEN 4 REG r10 DS 2 U 0 ITYPE 1 read) OK
MPU demo: PASS loops 10 faults RO-write 10 priv-read 10 priv-write 10 priv-exec 10 errors 0 | abnormal loops 10 faults 50 errors 0
```
The five `MPU abnormal` lines are printed once and must all end with `OK`. Then a `MPU demo: PASS` line is printed
every second, with increasing loop and fault counts.

Debugger (C-SPY Watch), the same result without UART:

| Variable | Expected |
|----------|----------|
| `pcMPUDemoStatus` | `"PASS"` (`"Running"` before the first check, `"FAIL"` on an error) |
| `ulMPUDemoChecks` | Increases once a second |
| `xROTaskStatus.ulErrors`, `xAbnormalStatus.ulErrors` | 0 |
| `xROTaskStatus.ulFaults[1..4]`, `xAbnormalStatus.ulFaults[1..5]` | Increase, not less than the `ulLoops` of the task |
| `xAbnormalStatus.ulRegisters[1..5]` | FEIC, FEPC, MEA, MEI of the table above |
| `ulMPUUnexpectedFaultFEPC` | 0. Otherwise the CPU stops in `_vMPUFaultEntry_Halt`: `ulMPUUnexpectedFaultFEPC`, `FEIC`, `MEA`, `MEI` and `Core` describe the fault |

## How to build and run the Demo Project
Open `U2B6_FreeRTOS_port.eww` with IAR Embedded Workbench for RH850 V3.20.2 or later, build it (**Project->Rebuild
All**, configuration Debug), then download and run it with C-SPY and the E2 emulator (device R7F70255X, RH850/U2B6).

Project settings:
- Source files: `src/main0.c` (`main()` calls `vStartMPUDemo()`), `src/mpu_demo.c`, `src/mpu_probes.s`,
  `startup/coldreset.s`, `startup/startup_PE0.s`, `startup/startup_PEn.s`, `drivers/Config_UART0.c`, the files of the
  port folder, the kernel sources, `portable/Common/mpu_wrappers_v2.c` and `portable/MemMang/heap_4.c`.
- Configuration: `freertos_config/FreeRTOSConfig.h` (with the MPU settings) and `freertos_config/memory_regions.h`.
- Linker configuration file `linker/U2Bx_FreeRTOS_MPU.icf`.

`main()` calls `vPortSetSCBTable()` (system call table of the port, used to yield, to start the scheduler and for the
system calls) before the scheduler starts. The port enables the MPU when the first task starts (`vPortSetupMPU`).

The IAR assembler runs the C preprocessor: the port assembler files and the startup files include
`freertos_config/memory_regions.h` (`PE1_USED` = 0, `PE2_USED` = 0, `configENABLE_FXU` = 1 (FXU of PE0), `configENABLE_MPU` = 1), and
`mpu_wrappers_v2_asm.S` includes `FreeRTOSConfig.h`. `FreeRTOSConfig.h` keeps its C declarations out of the
assembler (`__IAR_SYSTEMS_ASM__`).

MPU fault entry: the MIP/MDP vector (`startup/startup_PE0.s`, EBASE + 0x90) jumps to `_vMPUFaultEntry_PE0`, which
saves the scratch registers of the IAR calling convention (r1, r6 to r19, lp), r2, r5 and ep on the privileged fault
stack of the PE, with an 8-byte aligned stack pointer, loads the GP and TP values of the startup code, and calls
`ulMPUFaultHandler()` (`src/mpu_demo.c`).

## Linker configuration (linker/U2Bx_FreeRTOS_MPU.icf)
`linker/memory_regions.icf` defines the start address and the length of each memory area of the RH850/U2B6.
The MPU regions of the port are at fixed addresses. The symbols of the
region boundaries are defined in the linker configuration file and exported to the port (`define exported symbol`).
An end symbol is the address of the last byte of its region (inclusive end), as the port expects.

| Region (symbols) | Addresses | Contents |
|------------------|-----------|----------|
| Privileged flash (`__privileged_functions_start__`, `__privileged_functions_end__`) | 0x00000000 - 0x0001FFFF | RESET, ex_entry_PE0, .inttable_PE0, privileged_functions (kernel code, MPU fault entry), initial values of privileged_data |
| System calls (`__syscalls_flash_start__`, `__syscalls_flash_end__`) | 0x00020000 - 0x00021FFF | freertos_system_calls (start of the unprivileged flash) |
| Unprivileged flash (`__unprivileged_flash_start__`, `__unprivileged_flash_end__`) | 0x00020000 - end of the Code Flash | freertos_system_calls, application code, constants (User mode: read and execute) |
| Privileged RAM (`__privileged_ram_start__`, `__privileged_ram_end__`) | 0xFE000000 - 0xFE01FFFF | .mev_address (spinlock word), privileged_data (kernel data, FreeRTOS heap, MPU fault stacks) |
| Cluster RAM 0 | 0xFE020000 - | data and bss of the application (User mode: task regions only) |
| Local RAM CPU0 | 0xFDC00000 - | .stack (stack of main(), interrupt stack) |

The IAR compiler places the initialized and the zero-initialized `PRIVILEGED_DATA` objects in the same section
`privileged_data` (warning Be006, suppressed in `FreeRTOSConfig.h`); the linker initializes each object
(`initialize by copy { rw }`, INIT TABLE of the map file). With the data model medium, the compiler can access
`privileged_data` with GP relative addressing: the privileged RAM stays within 4 MB of the GP base (Cluster RAM 0).

## Status
Built with IAR Embedded Workbench for RH850 V3.20.2 (command line iarbuild): no errors, no warnings.
Validated on an RH850/U2B10 board (the project uses the U2B6 settings, a subset of U2B10): all tests pass.

C-SPY with the E2: set **Peripherals in debug** to **Running** (C-SPY driver menu, Hardware Setup). With
**Stopped**, OSTM0 and RLIN30 of the U2B do not run during the debug session (no tick, no UART output).
