# RH850 U2Bx FreeRTOS MPU SMP Demo with CC-RH Compiler

## Introduction
FreeRTOS MPU demo (MPU wrapper V2) for RH850/U2Bx (RH850G4MH), CC-RH compiler, SMP on PE0, PE1 and PE2
(`configNUMBER_OF_CORES = 3`). It runs the MPU tests below on PE0, PE1 and PE2, with the start-up of the PEs and the
inter-processor interrupts of the port. It uses the RH850 U2x port (port folder
`FreeRTOS/Source/portable/ThirdParty/Partner-Supported-Ports/CCRH/U2x`).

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

The RH850/U2B CPU may report 99H/98H instead of 91H/90H for an MDP/MIP of a User mode access; the demo accepts both
(`mpuFEIC_NORMALIZE`).

Before each access, the task tells the fault handler (`src/mpu_demo.c`) which fault it expects. The MIP/MDP entry
(`startup/startup_PE0.asm`, EBASE + 0x90) saves the caller-saved registers of the CC-RH ABI on the fault stack of the
PE, loads the GP value of the startup code and calls `ulMPUFaultHandler()`, which identifies the faulting task, checks
the exception code (FEIC bits 15-0), FEPC and MEA, records FEIC, FEPC, MEA and MEI, counts the expected fault and
returns the address to resume at. The accesses are the instructions of `src/mpu_probes.asm`, so the handler knows
their address and length. An unexpected fault is recorded in `ulMPUUnexpectedFault*` and halts in
`_vMPUFaultEntry_Halt`.

The Check task prints `PASS` when the tests above pass, every PE has handled expected MPU faults and, after the
RWAccess task has visited every PE, the RWAccess task has raised its fault on every PE.

The Check task is pinned to PE0: it prints with RLIN30, and after reset the peripheral
guard of RLIN30 (PBG51 channel 11) allows write accesses with SPID 0 (PE0) only.

`drivers/nanoprintf.h` is nanoprintf version 0.6.0, taken from the official repository [github.com/charlesnicholson/nanoprintf](https://github.com/charlesnicholson/nanoprintf).
The CC-RH library does not provide `vsnprintf()`: `R_Config_UART0_Printf()` uses `npf_vsnprintf()` through `VSNPRINTF()` of `device/compiler_support.h` to keep the text inside the transmit buffer.

## SMP and MPU
- The MPU of each PE is local. Each PE clears its MPU at reset (`coldreset.asm`), and the port enables the MPU and
  configures its regions on each PE when the first task starts there (`vPortSetupMPU`).
- `main()`, `main_PE1()` and `main_PE2()` call `vPortSetSCBTable()` before the scheduler starts on their PE: the port
  uses the SYSCALL instruction to yield, to start the scheduler and for the system calls.
- The MIP/MDP vector of each PE (`EBASE + 0x90`, `startup_PE0.asm` and `startup_PEn.asm`) jumps to
  `_vMPUFaultEntry_PEn` (`startup_PE0.asm`), which uses the fault stack of that PE (`ulMPUFaultStack[ PEID ]`), so that
  faults on several PEs at the same time do not share a stack. `ulMPUFaultHandler()` identifies the faulting task
  with `xTaskGetCurrentTaskHandleForCore( PEID )`.
- The tasks are created with `xTaskCreateRestrictedStaticAffinitySet()` and `xTaskCreateAffinitySet()` (kernel API,
  not MPU wrappers). The kernel handle of a statically created task is its task buffer, which the demo uses for
  `vTaskCoreAffinitySet()` and in the fault handler.
- The exception tables of all PEs are in the privileged flash, the interrupt tables outside the MPU regions of the port
  (see the section settings).
- `configIDLE_SHOULD_YIELD` = 0: with 1, the idle tasks keep the other PEn busy and the tick can be delayed.

Start-up of the PEs: PE0 initializes the RAM and the C runtime, then starts PE1 and PE2 (`vStartPEn`). `main_PE1()`
and `main_PE2()` wait for the inter-processor interrupt that PE0 sends in `xPortStartScheduler()`. `vStartPEn` waits
100 us before the start of each PEn: the start-ups of two CPUs must be at least 100 us apart.

## How to confirm the result
UART (Tera Term: TX pin P02_6, 115200 baud, 8N1). After about 1 s:
```
MPU demo: start, 3 PE(s)
MPU abnormal 1 st.b r7 to read-only   : FEIC 00020099 (code 099 UW) ... OK
...
MPU demo: PASS loops 10 faults RO-write 10 priv-read 10 priv-write 10 priv-exec 10 errors 0 | abnormal loops 10 faults 50 errors 0 | RW loops 100 errors 0 migrations 0 | PE0 faults 100 RW 100 PE1 faults 40 RW 0 PE2 faults 50 RW 0
```
Every line must show `PASS`: from the first check, PE0 (RWAccess), PE1 (ROAccess) and PE2 (Abnormal) have handled
faults, and from the fifth check (the RWAccess task has visited every PE) the `RW` count of every PE is not 0.

Debugger (CS+ Watch), the same result without UART:

| Variable | Expected |
|----------|----------|
| `pcMPUDemoStatus` | `"PASS"` (`"Running"` before the first check, `"FAIL"` on an error) |
| `ulMPUDemoChecks` | Increases once a second |
| `xROTaskStatus.ulErrors`, `xAbnormalStatus.ulErrors` | 0 |
| `xROTaskStatus.ulFaults[1..4]`, `xAbnormalStatus.ulFaults[1..5]` | Increase, not less than the `ulLoops` of the task |
| `xAbnormalStatus.ulRegisters[1..5]` | FEIC, FEPC, MEA, MEI of the table above |
| `ulMPUUnexpectedFaultFEPC` | 0. Otherwise the CPU stops in `_vMPUFaultEntry_Halt`: `ulMPUUnexpectedFaultFEPC`, `FEIC`, `MEA`, `MEI` and `Core` describe the fault |
| `ulMPUUnexpectedFaultCore` | PE of an unexpected fault (the CPU of that PE stops in `_vMPUFaultEntry_Halt`) |
| `ulMPUFaultsPerCore[0..2]` | Increase on every PE |
| `xRWTaskStatus.ulFaultsPerCore[0..2]` | Increase on every PE once the RWAccess task has visited it |
| `xRWTaskStatus.ulErrors` | 0 |

## How to build and run the Demo Project
Open `U2B6_FreeRTOS_port.mtpj` with CS+ (**File->Open**), build it (**Rebuild**), then download and run it with the
debugger (device R7F70255x, RH850/U2B6; the debugger connects to CPU0, CPU1 and CPU2).

Assembler options: `freertos_config/memory_regions.inc` (`PE1_USED` = 1, `PE2_USED` = 1, `configENABLE_MPU` = 1), with the
same values as `freertos_config/memory_regions.h`.

Source files: `src/main0.c`, `src/mpu_demo.c`, `src/mpu_probes.asm`, `startup/coldreset.asm`, `startup/startup_PE0.asm`,
`startup/startup_PEn.asm`, `startup/mpu_sections.asm`, `drivers/Config_UART0.c`, the files of the port folder
(including `mpu_wrappers_v2_asm.c`), the kernel sources, `portable/Common/mpu_wrappers_v2.c` and
`portable/MemMang/heap_4.c`.

## Section settings (CS+ Link Options)
```
RESET,STARTUP_CODE_PE0,STARTUP_CODE_PEn,STARTUP_CODE/00000000,ex_entry_PE0/00001000,ex_entry_PE1/00001400,ex_entry_PE2/00001800,privileged_functions.text,privileged_data.data,mpu_pf_end,mpu_uf_start,mpu_sc_start,freertos_system_calls.text,mpu_sc_end,.const,.INIT_BSEC.const,.INIT_DSEC.const,.data,.text,mpu_uf_end/00004000,.inttable_PE0.const/00040000,.inttable_PE1.const/00041000,.inttable_PE2.const/00042000,.stack.bss/FDC00000,.stack_pe1.bss/FDA00000,.stack_pe2.bss/FD800000,mpu_pr_start,privileged_data.data.R,privileged_data.bss,mpu_pr_end,.data.R,.bss,.mev_address.bss/FE000000
```

| Address    | Sections | MPU region |
|------------|----------|------------|
| 0x00000000 | RESET, STARTUP_CODE_PE0, STARTUP_CODE_PEn, STARTUP_CODE | Privileged flash |
| 0x00001000 | ex_entry_PE0, ex_entry_PE1 (0x1400), ex_entry_PE2 (0x1800) | Privileged flash |
| 0x00004000 | privileged_functions.text, privileged_data.data (initial values), mpu_pf_end | Privileged flash |
| After mpu_pf_end | mpu_uf_start, mpu_sc_start, freertos_system_calls.text, mpu_sc_end, .const, .INIT_BSEC.const, .INIT_DSEC.const, .data, .text, mpu_uf_end | Unprivileged flash |
| 0x00040000 | .inttable_PE0.const, .inttable_PE1.const (0x41000), .inttable_PE2.const (0x42000) | None |
| 0xFDC00000, 0xFDA00000, 0xFD800000 | .stack.bss, .stack_pe1.bss, .stack_pe2.bss (stack of main(), main_PE1() and main_PE2(), interrupt stack of each PE) | None |
| 0xFE000000 | mpu_pr_start, privileged_data.data.R, privileged_data.bss, mpu_pr_end | Privileged RAM |
| After mpu_pr_end | .data.R, .bss, .mev_address.bss (spinlock word of the port) | None (task regions only) |

The privileged flash ends at `mpu_pf_end` and the privileged RAM at `mpu_pr_end`: the size of each region follows
its contents. The interrupt tables at 0x00040000 are outside the MPU regions of the port: the MPU does not check
the Supervisor mode accesses (MPM.SVP = 0).

ROM to RAM mapped sections: `.data=.data.R`, `privileged_data.data=privileged_data.data.R`.
The startup code (`startup_PE0.asm`) copies `privileged_data.data` and clears `privileged_data.bss` with `.data` and `.bss`.

Symbol (Link Options, `-define`): `__privileged_functions_start__=0`.

The other MPU region symbols of the port are labels of the `mpu_*` marker sections in `startup/mpu_sections.asm`.
The CC-RH linker cannot assign section addresses to symbols with `-define`, so every marker section is placed at a
region boundary. An end marker is the last word of its region, and its symbol is the address of the last byte of
the region (inclusive end), as the port expects. The boundaries are 4-byte aligned: the MPU matches word addresses,
and the port asserts it.

| Marker section | Symbol |
|----------------|--------|
| `mpu_pf_end`   | `__privileged_functions_end__` |
| `mpu_uf_start` | `__unprivileged_flash_start__` |
| `mpu_uf_end`   | `__unprivileged_flash_end__` |
| `mpu_sc_start` | `__syscalls_flash_start__` |
| `mpu_sc_end`   | `__syscalls_flash_end__` |
| `mpu_pr_start` | `__privileged_ram_start__` |
| `mpu_pr_end`   | `__privileged_ram_end__` |

## Status
Built with CS+ V8.16.00 and CC-RH V2.08.00. Validated on an RH850/U2B10 board (the project uses the U2B6 settings, a subset of U2B10): all tests pass, the RWAccess task
raises its fault on PE0, PE1 and PE2.
