/*
 * Link script for maplesu_l3.ko: drop what the module never reaches, keep what the
 * loader needs.
 *
 * maplesu_l3.c reaches only two things in maplesu_boot_sdk.c (the AVC redirect and
 * the root handover), but the whole SDK translation unit is linked: command(),
 * bootstrap(), sdk_execve(), msu_boot_sdk_control() and friends are code no
 * reachable path enters. Module .text is what module_alloc() must place as one
 * contiguous run inside a 128 MB region, so unreachable code is not free.
 *
 * ORDER MATTERS AND IS NOT COSMETIC. arm64's module_finalize() looks up .plt,
 * .init.plt and .text.ftrace_trampoline by name and answers -ENOEXEC when one is
 * missing ("module PLT section(s) missing"). A generic "*(\.text .text.*)" placed
 * before the dedicated output sections swallows .text.ftrace_trampoline into .text,
 * the section then does not exist, and the module is refused at load time. Every
 * special section therefore comes first, and the catch-all .text last.
 *
 * What is pinned and why:
 *   __this_module   the kernel finds it by name in .gnu.linkonce.this_module
 *   init_module     do_one_initcall() reaches it through this_module.init
 *   cleanup_module  this_module.exit, and the only undo remove_module() can run
 *   .modinfo        license= / vermagic= / name= / depends=
 *   __versions      one modversion_info per import; absent means try_to_force_load
 *   .plt .init.plt .text.ftrace_trampoline  module_finalize refuses without them
 * Anything missed becomes a load-time failure, so this file is explicit rather than
 * a catch-all.
 */
SECTIONS
{
  /* ---- loader-required sections first, so no wildcard can absorb them ---- */
  .plt : { KEEP(*(.plt)) }
  .init.plt : { KEEP(*(.init.plt)) }
  .text.ftrace_trampoline : { KEEP(*(.text.ftrace_trampoline)) }

  .gnu.linkonce.this_module : {
    KEEP(*(.gnu.linkonce.this_module))
  }

  .modinfo : { KEEP(*(.modinfo)) }

  __versions : { KEEP(*(__versions)) }

  /* ---- the module's own code ---- */
  .init.text : {
    KEEP(*(.init.text .init.text.*))
  }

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

  .rodata : {
    KEEP(*(.rodata .rodata.*))
    *(.rodata.str1.1)
  }

  .data : {
    KEEP(*(.data .data.*))
  }

  .bss : {
    KEEP(*(.bss .bss.*))
    *(COMMON)
  }

  .note.GNU-stack : { *(.note.GNU-stack) }
  .comment : { *(.comment) }
  .llvm_addrsig : { *(.llvm_addrsig) }

  /DISCARD/ : {
    *(.eh_frame) *(.eh_frame_hdr) *(.note.GNU.property)
  }
}
