/*
 * GHS linker directives of the RH850/U2B6 FreeRTOS MPU demos.
 *
 * The start address and the length of each memory area of the RH850/U2B6 are defined in memory_regions.ld.
 * The linker runs the C preprocessor on the linker files (--preprocess_linker_directive in FreeRTOS.mak).
 *
 *   Code Flash      RESET (0x00000000), exception tables and interrupt tables of PE0 / PE1 / PE2, code and constants.
 *   Cluster RAM 0   Spinlock word of the port (.mev_address, MEV_ADDRESS_START), data, bss and the FreeRTOS heap.
 *   Local RAM CPU0  System and interrupt stack of PE0 (.stack).
 *   Local RAM CPU1  System and interrupt stack of PE1 (.stack_pe1).
 *   Local RAM CPU2  System and interrupt stack of PE2 (.stack_pe2).
 *
 * The startup code of the demo writes every word of the RAM areas, then the GHS library start-up code copies the
 * initialized data, clears the zero-initialized data and calls main().
 */

#include "memory_regions.ld"

/*---------------------------------------------------------------------------------------------------------------------
 * Memory regions
 *-------------------------------------------------------------------------------------------------------------------*/
MEMORY
{
  CODE_FLASH      : ORIGIN = CODE_FLASH_START,      LENGTH = CODE_FLASH_LENGTH
  LOCAL_RAM_CPU0  : ORIGIN = LOCAL_RAM_CPU0_START,  LENGTH = LOCAL_RAM_CPU0_LENGTH
  LOCAL_RAM_CPU1  : ORIGIN = LOCAL_RAM_CPU1_START,  LENGTH = LOCAL_RAM_CPU1_LENGTH
  LOCAL_RAM_CPU2  : ORIGIN = LOCAL_RAM_CPU2_START,  LENGTH = LOCAL_RAM_CPU2_LENGTH
  CLUSTER_RAM_0   : ORIGIN = CLUSTER_RAM_0_START,   LENGTH = CLUSTER_RAM_0_LENGTH
}

SECTIONS
{
  /*-------------------------------------------------------------------------------------------------------------------
   * Code Flash
   *
   * RESET at CODE_FLASH_START: reset entry of all PEs.
   * Exception tables (EBASE) and interrupt tables (INTBP) of each PE: 512-byte aligned.
   *-----------------------------------------------------------------------------------------------------------------*/
  /* Privileged flash: RESET, exception tables, interrupt tables and kernel code, Supervisor mode only. */
  __privileged_functions_start__ = MEMADDR(CODE_FLASH);

  RESET          CODE_FLASH_START  align(512)  :> CODE_FLASH
  ex_entry_PE0                     align(512)  :>.
  .inttable_PE0                    align(512)  :>.
  ex_entry_PE1                     align(512)  :>.
  .inttable_PE1                    align(512)  :>.
  ex_entry_PE2                     align(512)  :>.
  .inttable_PE2                    align(512)  :>.

  privileged_functions             align(4)    :>.

  /*
   * Unprivileged flash: starts with the system call wrappers, executable in User mode.
   * The RH850 MPU ignores the 2 low bits of the region addresses: the boundary between the privileged and the
   * unprivileged flash is the 4-byte aligned start of freertos_system_calls.
   */
  freertos_system_calls            align(4)    :>.
  __privileged_functions_end__   = addr(freertos_system_calls) - 1;
  __unprivileged_flash_start__   = addr(freertos_system_calls);
  __syscalls_flash_start__       = addr(freertos_system_calls);
  __syscalls_flash_end__         = endaddr(freertos_system_calls) - 1;

  /* Constants and code */
  .rozdata                                     :>.
  .robase                          align(4)    :>.
  .rosdata                         align(4)    :>.
  .rodata                          align(4)    :>.
  .text                            align(4)    :>.

  /* Internal sections of the GHS compiler, linker and library */
  .fixaddr                         align(4)    :>.
  .fixtype                         align(4)    :>.
  .secinfo                         align(4)    :>.
  .syscall                         align(4)    :>.

  /* Initial values of the initialized data, copied to the RAM by the GHS library start-up code */
  .romdata                         ROM(.data)    :>.
  .romzdata                        ROM(.zdata)   :>.
  .romsdata                        ROM(.sdata)   :>.
  .romtdata                        ROM(.tdata)   :>.
  .romsldata                       ROM(.sldata)  :>.
  .romprivileged_data              ROM(privileged_data)  :>.
  __unprivileged_flash_end__     = . - 1;

  /*-------------------------------------------------------------------------------------------------------------------
   * Cluster RAM 0
   *
   * Spinlock word of the port at MEV_ADDRESS_START, then the data and the bss (with the FreeRTOS heap).
   *-----------------------------------------------------------------------------------------------------------------*/
  .mev_address   MEV_ADDRESS_START  align(4)  :> CLUSTER_RAM_0

  /*
   * Privileged RAM: kernel data, Supervisor mode only.
   * All the privileged_data input sections are initialized data, as described in FreeRTOSConfig.h.
   * The GHS startup code copies the initial values from ROM(privileged_data).
   */
  privileged_data                  align(4)    : { *(privileged_data) } > CLUSTER_RAM_0
  __privileged_ram_start__       = addr(privileged_data);
  __privileged_ram_end__         = endaddr(privileged_data) - 1;

  .data                            align(4)    :>.
  .sdabase                         align(4)    :>.
  .zdata                           align(4)    :>.
  .sldata                          align(4)    :>.
  .sdata                           align(4)    :>.
  .tdata                           align(4)    MAX_SIZE(0x0100)  :>.

  .bss                             align(4)    :>.
  .zbss                            align(4)    :>.
  .slbss                           align(4)    :>.
  .sbss                            align(4)    :>.

  /*-------------------------------------------------------------------------------------------------------------------
   * Stacks: system stack of each PE, also used as the interrupt stack of the PE.
   * The startup code of the demo defines the size of each stack.
   *-----------------------------------------------------------------------------------------------------------------*/
  .stack                           align(8)    :> LOCAL_RAM_CPU0
  .stack_pe1                       align(8)    :> LOCAL_RAM_CPU1
  .stack_pe2                       align(8)    :> LOCAL_RAM_CPU2

  /*-------------------------------------------------------------------------------------------------------------------
   * Start and end of the memory areas, for the startup code (RAM initialization)
   *-----------------------------------------------------------------------------------------------------------------*/
  ___ghs_romstart   = MEMADDR(CODE_FLASH);
  ___ghs_romend     = MEMENDADDR(CODE_FLASH);

  ___ghs_ramstart   = MEMADDR(LOCAL_RAM_CPU0);
  ___ghs_ramend     = MEMENDADDR(LOCAL_RAM_CPU0);

  ___ghs_ram1start  = MEMADDR(LOCAL_RAM_CPU1);
  ___ghs_ram1end    = MEMENDADDR(LOCAL_RAM_CPU1);

  ___ghs_ram2start  = MEMADDR(LOCAL_RAM_CPU2);
  ___ghs_ram2end    = MEMENDADDR(LOCAL_RAM_CPU2);

  ___ghs_cram0start = MEMADDR(CLUSTER_RAM_0);
  ___ghs_cram0end   = MEMENDADDR(CLUSTER_RAM_0);

  /*
   * Region symbols of the port for C code.
   * The GHS compiler adds a leading underscore to C names.
   */
  ___privileged_functions_start__ = __privileged_functions_start__;
  ___privileged_functions_end__   = __privileged_functions_end__;
  ___unprivileged_flash_start__   = __unprivileged_flash_start__;
  ___unprivileged_flash_end__     = __unprivileged_flash_end__;
  ___syscalls_flash_start__       = __syscalls_flash_start__;
  ___syscalls_flash_end__         = __syscalls_flash_end__;
  ___privileged_ram_start__       = __privileged_ram_start__;
  ___privileged_ram_end__         = __privileged_ram_end__;
}
