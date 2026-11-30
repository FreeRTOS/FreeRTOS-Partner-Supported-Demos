# RH850 U2Bx FreeRTOS MPU SMP Demo with GHS Compiler

## Introduction
FreeRTOS MPU demo (MPU wrapper V2) for RH850/U2B6 (RH850G4MH), GHS compiler, SMP on PE0, PE1 and PE2
(`configNUMBER_OF_CORES = 3`). It runs the MPU tests below on PE0, PE1 and PE2, with the start-up of the PEs and the
inter-processor interrupts of the port. It uses the RH850 U2x port (port folder
`FreeRTOS/Source/portable/ThirdParty/Partner-Supported-Ports/GHS/U2x`).

| Task     | Mode       | PE | What it does |
|----------|------------|----|--------------|
| RWAccess | User       | Moves PE0 -> PE1 -> PE2 every second | Writes to `ulSharedMemory`, and writes to the privileged RAM (expected MDP) in every loop |
| ROAccess | User       | PE1 | Runs the tests of the ROAccess table below every 100 ms |
| Abnormal | User       | PE2 | Makes the accesses of the Abnormal table below every 100 ms and checks the MPU exception registers |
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
(refer to the RH850/U2B User's Manual: Hardware for the FEIC and MEI fields):

| Test | FEIC | FEPC | MEA | MEI (LEN, REG, DS, U, ITYPE, RW) |
|------|------|------|-----|----------------------------------|
| `st.b r7` to `ulSharedMemory + 1` (read-only) | `00020091H` (UW, MDP) | `st.b` | `ulSharedMemory + 1` | `40070003H` (4, r7, byte, 0, 1, write) |
| `st.h r7` to `ulSharedMemory + 2` (read-only) | `00020091H` (UW, MDP) | `st.h` | `ulSharedMemory + 2` | `40070203H` (4, r7, half-word, 0, 1, write) |
| `st.w r7` to `ulSharedMemory + 4` (read-only) | `00020091H` (UW, MDP) | `st.w` | `ulSharedMemory + 4` | `40070403H` (4, r7, word, 0, 1, write) |
| Call of `ulDataCode` (read/write, execute never) | `00040090H` (UX, MIP) | `ulDataCode` | `ulDataCode` (PC) | Not updated by MIP |
| `ld.w r10` from `MSR_OSTM` (peripheral, no region) | `00010091H` (UR, MDP) | `ld.w` | `0xFF981180` | `400A0402H` (4, r10, word, 0, 1, read) |

Before each access, the task tells the fault handler (`src/mpu_demo.c`) which fault it expects. The MIP/MDP entry
(`startup/startup_PE0.850`, EBASE + 0x90) saves the registers, loads the GP value of the startup code and calls
`ulMPUFaultHandler()`, which checks the exception code (FEIC bits 15-0), FEPC and MEA, records FEIC, FEPC, MEA and
MEI, counts the expected fault and returns the address to resume at. The accesses are the instructions of
`src/mpu_probes.850`, so the handler knows their address and length. An unexpected fault is recorded in
`ulMPUUnexpectedFault*` and halts in `_vMPUFaultEntry_Halt`. The Check task compares all recorded registers with the
table above.

The Check task prints `PASS` when the tests above pass, every PE has handled expected MPU faults and, after the
RWAccess task has visited every PE, the RWAccess task has raised its fault on every PE:
```
Start TESTING:
MPU demo: start, 3 PE(s)
MPU abnormal 1 st.b r7 to read-only   : FEIC 00020099 (code 099 UW) FEPC 0000xxxx MEA fexxxxxx MEI 40070003 (LEN 4 REG r7 DS 0 U 0 ITYPE 1 write) OK
...
MPU abnormal 4 execute data region    : FEIC 00040098 (code 098 UX) FEPC fexxxxxx MEA fexxxxxx MEI not updated by MIP OK
...
MPU demo: PASS loops 10 faults RO-write 10 priv-read 10 priv-write 10 priv-exec 10 errors 0 | abnormal loops 10 faults 50 errors 0 | RW loops 100 errors 0 migrations 0 | PE0 faults 100 RW 100 PE1 faults 40 RW 0 PE2 faults 50 RW 0
```
On RH850/U2B6 the CPU reports 99H/98H instead of 91H/90H for an MDP/MIP of a User mode access; the demo accepts both
(`mpuFEIC_NORMALIZE` in `src/mpu_demo.c`).

## SMP and MPU
- The MPU of each PE is local. Each PE clears its MPU at reset (`coldreset.850`), and the port enables the MPU and
  configures its regions on each PE when the first task starts there (`vPortSetupMPU`).
- `main()`, `main_PE1()` and `main_PE2()` call `vPortSetSCBTable()` before the scheduler starts on their PE: the port
  uses the SYSCALL instruction to yield, to start the scheduler and for the system calls.
- The MIP/MDP vector of each PE (`EBASE + 0x90`) jumps to `_vMPUFaultEntry_PEn` (`startup_PE0.850`), which uses
  the fault stack of that PE (`ulMPUFaultStack[ PEID ]`), so that faults on several PEs at the same time do not share a
  stack. `ulMPUFaultHandler()` identifies the faulting task with `xTaskGetCurrentTaskHandleForCore( PEID )`.
- The tasks are created with `xTaskCreateRestrictedStaticAffinitySet()`, the Check task with `xTaskCreateAffinitySet()`.
  The handle returned by the MPU wrappers is an index of the kernel object pool; the kernel handle of a statically
  created task is its task buffer, which the demo uses for `vTaskCoreAffinitySet()` and in the fault handler.
- The vectors and interrupt tables of all PEs are in the privileged flash, 512-byte aligned (EBASE, INTBP).
- With the GHS compiler, the first `PRIVILEGED_DATA` variable of a file sets the storage type of the `privileged_data`
  section in the file. `FreeRTOSConfig.h` places an initialized variable (`ulPrivilegedDataAnchor`) first in each kernel
  and port file, and `mpu_demo.c` declares one before the other `PRIVILEGED_DATA` variables of the file. As a result,
  every privileged variable stays in `privileged_data`.

## FXU
Only CPU0 (PE0) of RH850/U2B6 has an FXU (refer to the RH850/U2B User's Manual: Hardware; the FXU of CPU2 exists only
on FCC devices). PSW.CU1 is fixed to 0 on a PE without FXU. - `startup_PE0.850` sets PSW.CU0 and CU1 (FPU and FXU),
`startup_PEn.850` sets PSW.CU0 only. - `configENABLE_FXU = 1`: every task context has room for FXSR and FXXP, so that
a task can move between the PEs, and the port saves and restores them only when PSW.CU1 is set (portSAVE_CONTEXT,
portRESTORE_CONTEXT), that is on PE0. The RWAccess task moves between PE0 (with FXU) and PE1, PE2 (without) and
exercises this path. - A task that executes FXU instructions must be pinned to PE0: on PE1 and PE2 an FXU instruction
raises a UCPOP exception.

## Start-up of the PEs
`coldreset.850` is the reset entry of all PEs. PE0 clears the RAM (`startup_PE0.850`), the GHS library initializes
the C runtime, then `main()` starts PE1 and PE2 (`vStartPEn()`, `coldreset.850`). `main_PE1()` and `main_PE2()`
call `vPortSetSCBTable()`, set the inter-processor interrupt of their PE (`vPortSetupEIC1()`, `vPortEIC1()`) and
wait for the interrupt that PE0 sends in `xPortStartScheduler()`.
`vStartPEn()` waits 100 us before the start of each PEn: the start-ups of two CPUs must be at least 100 us apart.

## Status
Built with GHS comp_202514. Validated on an RH850/U2B10 board (the project uses the U2B6 settings, a subset of U2B10): all tests pass.
`configTIMER_CLOCK_HZ` must be the count clock of OSTM (CLKC_HSB_OSTM, refer to the RH850/U2B User's Manual: Hardware).

## Build
`FreeRTOS.bat` builds the demo (clean and build) with `linker/U2Bx_FreeRTOS_MPU.ld` and `linker/memory_regions.ld`.
Set the environment variable `COMPILER_INSTALL_DIR` to the directory of the GHS compiler (`FreeRTOS.bat` uses
`C:\ghs_rh850\comp_202514` when it is not set), and `GNUMAKE` to the directory of `make.exe` (otherwise the `make` of
the PATH is used). Debug the output file **obj\ghs\App_FreeRTOS.out** in the GHS MULTI IDE.

The startup files read `PE1_USED` and `PE2_USED` (both 1) from `freertos_config/memory_regions.h`.
The port assembler file reads `configNUMBER_OF_CORES`, `configENABLE_FPU`, `configENABLE_FXU`, `configENABLE_MPU` and
`configUSE_MPU_WRAPPERS_V1` from `freertos_config/memory_regions.h`, which FreeRTOSConfig.h includes.

Source files: `src/main0.c`, `src/mpu_demo.c`, `src/mpu_probes.850`, `startup/coldreset.850`, `startup/startup_PE0.850`,
`startup/startup_PEn.850`, the files of the port folder, the kernel sources, `portable/MemMang/heap_4.c` and
`portable/Common/mpu_wrappers_v2.c`.

## Memory layout (linker/U2Bx_FreeRTOS_MPU.ld)
| Region | Contents | Access |
|--------|----------|--------|
| `__privileged_functions_start__` .. `__privileged_functions_end__` | Vectors and interrupt tables of PE0, PE1, PE2, `privileged_functions` | Supervisor mode |
| `__unprivileged_flash_start__` .. `__unprivileged_flash_end__` | `freertos_system_calls` first, then application code and constants | User mode: read and execute |
| `__privileged_ram_start__` .. `__privileged_ram_end__` | `privileged_data` in Cluster RAM 0, after the spinlock word of the port (`.mev_address`) | Supervisor mode |
| Local RAM of PE0, PE1, PE2 | `.stack`, `.stack_pe1`, `.stack_pe2` (stack of main and interrupt stack of each PE) | No User mode region |
