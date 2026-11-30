; Boundaries of the MPU regions of the RH850 port (port.c), for CC-RH:
;   The linker option -start places each marker section at a region boundary.
;   The linker option -define sets __privileged_functions_start__ to 0.
;   The port uses the address of the last byte as the end of a region.
;
; Start marker section: The first word of the region.
;   The symbol is the address of the first byte of the region.
;
; End marker section: The last word of the region.
;   The symbol is the address of the last byte of the region.

  .section "mpu_pf_end", const
  .align 4
  .public __privileged_functions_end__
  .db 0, 0, 0
__privileged_functions_end__:
  .db 0

  .section "mpu_uf_start", const
  .public __unprivileged_flash_start__
__unprivileged_flash_start__:
  .dw 0

  .section "mpu_uf_end", const
  .align 4
  .public __unprivileged_flash_end__
  .db 0, 0, 0
__unprivileged_flash_end__:
  .db 0

  .section "mpu_sc_start", const
  .public __syscalls_flash_start__
__syscalls_flash_start__:
  .dw 0

  .section "mpu_sc_end", const
  .align 4
  .public __syscalls_flash_end__
  .db 0, 0, 0
__syscalls_flash_end__:
  .db 0

  .section "mpu_pr_start", bss
  .public __privileged_ram_start__
__privileged_ram_start__:
  .ds 4

  .section "mpu_pr_end", bss
  .align 4
  .public __privileged_ram_end__
  .ds 3
__privileged_ram_end__:
  .ds 1
