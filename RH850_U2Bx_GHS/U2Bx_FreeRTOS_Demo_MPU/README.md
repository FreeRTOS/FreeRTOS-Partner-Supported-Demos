# RH850 U2Bx FreeRTOS MPU Demo with GHS Compiler

## Introduction
FreeRTOS MPU demo (MPU wrapper V2) for RH850/U2Bx (RH850G4MH), GHS compiler, single core.
It uses the RH850 U2x port (port folder `FreeRTOS/Source/portable/ThirdParty/Partner-Supported-Ports/GHS/U2x`:
`port.c`, `portmacro.h`, `portasm.850`, `mpu_wrappers_v2_asm.c`) and `portable/Common/mpu_wrappers_v2.c` of the kernel.

The demo checks the MPU regions of the tasks and the protection of the kernel.

| Task     | Mode       | What it does |
|----------|------------|--------------|
| RWAccess | User       | Has read/write access to `ulSharedMemory` and writes to it |
| ROAccess | User       | Has read-only access to `ulSharedMemory`. Runs the tests below every 100 ms |
| Abnormal | User       | Makes accesses that the MPU must reject and checks the MPU exception registers. Every 100 ms |
| Check    | Supervisor | Verifies the results once a second and prints them with `configPRINTF()` |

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

Output in the I/O tab of the GHS MULTI debugger (the addresses depend on the build):
```
Start TESTING:
MPU demo: start, 1 PE(s)
MPU abnormal 1 st.b r7 to read-only   : FEIC 00020099 (code 099 UW) FEPC 0000xxxx MEA fexxxxxx MEI 40070003 (LEN 4 REG r7 DS 0 U 0 ITYPE 1 write) OK
...
MPU abnormal 4 execute data region    : FEIC 00040098 (code 098 UX) FEPC fexxxxxx MEA fexxxxxx MEI not updated by MIP OK
...
MPU demo: PASS loops 10 faults RO-write 10 priv-read 10 priv-write 10 priv-exec 10 errors 0 | abnormal loops 10 faults 50 errors 0
```
The RH850/U2B CPU reports 99H/98H instead of 91H/90H for an MDP/MIP of a User mode access; the demo accepts both
(`mpuFEIC_NORMALIZE`).

The boundaries of the fixed regions must be 4-byte aligned: MPLA and MPUA hold word addresses, and the hardware
handles bits 1 and 0 of the maximum address as 1 (refer to the RH850/U2B User's Manual: Hardware).
`linker/U2Bx_FreeRTOS_MPU.ld` places the boundary between the privileged and the unprivileged flash at the 4-byte
aligned start of `freertos_system_calls`, and the port asserts that the fixed regions are aligned.

## Status
Validated on an RH850/U2B10 board (the project uses the U2B6 settings, a subset of U2B10): all tests pass.
`configTIMER_CLOCK_HZ` must be the count clock of OSTM (CLKC_HSB_OSTM, refer to the RH850/U2B User's Manual: Hardware).

## Build
`FreeRTOS.bat` builds the demo (clean and build) with `linker/U2Bx_FreeRTOS_MPU.ld` and `linker/memory_regions.ld`.
Set the environment variable `COMPILER_INSTALL_DIR` to the directory of the GHS compiler (`FreeRTOS.bat` uses
`C:\ghs_rh850\comp_202514` when it is not set), and `GNUMAKE` to the directory of `make.exe` (otherwise the `make` of
the PATH is used). Debug the output file **obj\ghs\App_FreeRTOS.out** in the GHS MULTI IDE.

The startup files read `PE1_USED` and `PE2_USED` (both 0) from `freertos_config/memory_regions.h`.
The port assembler file reads `configNUMBER_OF_CORES`, `configENABLE_FPU`, `configENABLE_FXU`, `configENABLE_MPU` and
`configUSE_MPU_WRAPPERS_V1` from `freertos_config/memory_regions.h`, which FreeRTOSConfig.h includes.

`main()` calls `vPortSetSCBTable()` (system call table of the port, used to yield, to start the scheduler and for the
system calls) before the scheduler starts. The port enables the MPU when the first task starts (`vPortSetupMPU`).

Source files: `src/main0.c`, `src/mpu_demo.c`, `src/mpu_probes.850`, `startup/coldreset.850`, `startup/startup_PE0.850`,
`startup/startup_PEn.850`, the files of the port folder (including `mpu_wrappers_v2_asm.c`), the kernel sources,
`portable/MemMang/heap_4.c` and `portable/Common/mpu_wrappers_v2.c`.

With the GHS compiler, the first `PRIVILEGED_DATA` variable of a file sets the storage type of the `privileged_data`
section in the file. `FreeRTOSConfig.h` places an initialized variable (`ulPrivilegedDataAnchor`) first in each kernel
and port file, and `mpu_demo.c` declares one before the other `PRIVILEGED_DATA` variables of the file. As a result,
every privileged variable stays in `privileged_data`.

## Memory layout (linker/U2Bx_FreeRTOS_MPU.ld)
| Region | Contents | Access |
|--------|----------|--------|
| `__privileged_functions_start__` .. `__privileged_functions_end__` | Vectors, interrupt table, `privileged_functions` (kernel code, MPU fault entry) | Supervisor mode |
| `__unprivileged_flash_start__` .. `__unprivileged_flash_end__` | `freertos_system_calls` first, then application code and constants | User mode: read and execute |
| `__syscalls_flash_start__` .. `__syscalls_flash_end__` | `freertos_system_calls` | The port accepts the SYSCALL of an MPU wrapper only from this region |
| `__privileged_ram_start__` .. `__privileged_ram_end__` | `privileged_data` in Cluster RAM, after the spinlock word of the port (`.mev_address`) | Supervisor mode |

The end symbols are the address of the last byte of the region (inclusive), as the port expects.
The GHS startup code copies the initial values of `privileged_data` from `ROM(privileged_data)`.
