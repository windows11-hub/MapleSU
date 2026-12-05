/*
 * Link script for maplesu_l3.ko: drop what the module never reaches, keep what the
 * loader needs.
 *
 * maplesu_l3.c only calls two things out of maplesu_boot_sdk.c
 * (msu_boot_sdk_avc_redirect and the root handover), but the whole SDK translation
 * unit is linked - command(), bootstrap(), sdk_execve(), msu_boot_sdk_control() and
 * friends are ~10 KB of .text that no reachable path enters. Module .text is what
 * module_alloc() has to place as one contiguous run inside a 128 MB region, so
 * unreachable code is not free: it was the difference between an order-2 and an
 * order-3 request.
 *
 * --gc-sections needs -ffunction-sections -fdata-sections on every TU, and it needs
 * a root set. Everything the kernel touches by name or by section is KEEP()'d here;
 * everything else is collected.
 *
 * What the loader requires, and why each one is pinned:
 *   __this_module   - the kernel finds it by name in .gnu.linkonce.this_module
 *   init_module     - do_one_initcall() calls it through this_module.init
 *   cleanup_module  - this_module.exit, and the only undo remove_module() can run
 *   .modinfo        - license= / vermagic= / name= / depends=
 *   __versions      - one modversion_info per import; absent means try_to_force_load
 *   .plt / .init.plt / .text.ftrace_trampoline - module_finalize refuses without them
 * Anything missed here becomes a load-time failure, so the file is deliberately
 * explicit instead of using a catch-all.
 */
SECTIONS
{
  .text : {
    /* Entry points the kernel reaches by pointer, never by relocation. */
    KEEP(*(.text.init_module))
    KEEP(*(.text.cleanup_module))
    KEEP(*(.text.maplesu_l3_pre))
    KEEP(*(.text.maplesu_avc_pre))
    KEEP(*(.text.memcpy))
    KEEP(*(.text.memset))
    KEEP(*(.text.memmove))
    /* Everything still reachable from those roots. */
    *(.text .text.*)
  }

  .init.text : {
    KEEP(*(.init.text .init.text.*))
  }

  .rodata : {
    KEEP(*(.rodata .rodata.*))
  }

  .rodata.str1.1 : {
    *(.rodata.str1.1)
  }

  .data : {
    *(.data .data.*)
  }

  .bss : {
    KEEP(*(.bss .bss.*))
    *(COMMON)
  }

  /*
   * The loader-facing objects are emitted by l3_glue.s, which already puts them in
   * their final sections. They are listed with KEEP so a later change to the glue
   * cannot be collected by accident.
   */
  .gnu.linkonce.this_module : {
    KEEP(*(.gnu.linkonce.this_module))
  }

  .modinfo : {
    KEEP(*(.modinfo))
  }

  __versions : {
    KEEP(*(__versions))
  }

  .plt : { KEEP(*(.plt)) }
  .init.plt : { KEEP(*(.init.plt)) }
  .text.ftrace_trampoline : { KEEP(*(.text.ftrace_trampoline)) }

  .note.GNU-stack : { *(.note.GNU-stack) }

  /* Everything the linker would otherwise keep implicitly. */
  .comment : { *(.comment) }
  .llvm_addrsig : { *(.llvm_addrsig) }

  /DISCARD/ : {
    *(.eh_frame) *(.eh_frame_hdr) *(.note.GNU.property)
  }
}
