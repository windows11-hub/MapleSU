/*
 * Link script for maplesu_l3.ko: drop what the module never reaches, keep what the
 * loader needs.
 *
 * maplesu_l3.c reaches only two things in maplesu_boot_sdk.c (the AVC redirect and
 * the root handover), but the whole SDK translation unit is linked: command(),
 * bootstrap(), sdk_execve(), msu_boot_sdk_control() and friends are ~10 KB of code
 * no reachable path enters. Module .text is what module_alloc() must place as one
 * contiguous run inside a 128 MB region, so unreachable code is not free.
 *
 * TWO RULES MAKE THIS WORK, and both were learned by getting them wrong:
 *
 * 1. ORDER. arm64's module_finalize() looks up .plt, .init.plt and
 *    .text.ftrace_trampoline by name and answers -ENOEXEC when one is missing. A
 *    generic "*(\.text .text.*)" placed before those output sections swallows
 *    .text.ftrace_trampoline into .text, the section then does not exist, and the
 *    module is refused. Every special section therefore comes first, catch-all last.
 *
 * 2. KEEP ONLY THE ROOTS. KEEP marks a section as a garbage-collection root. Writing
 *    "KEEP(*(.text .text.*))" roots *every* function, so --gc-sections has nothing
 *    left to collect - the script then only reorders sections and the module gets
 *    bigger instead of smaller. Only the symbols the kernel reaches by pointer are
 *    KEEP()'d; everything else is a plain wildcard that follows relocations.
 *
 * Roots, and why each one:
 *   __this_module   the kernel finds it by name in .gnu.linkonce.this_module
 *   init_module     do_one_initcall() reaches it through this_module.init
 *   cleanup_module  this_module.exit, and the only undo remove_module() can run
 *   .modinfo        license= / vermagic= / name= / depends=
 *   __versions      one modversion_info per import; absent means try_to_force_load
 *   .plt .init.plt .text.ftrace_trampoline  module_finalize refuses without them
 * The kprobe callbacks are reached through a struct field the compiler cannot see,
 * so they are roots too. Anything missed becomes a load-time failure, so the list is
 * explicit rather than a catch-all.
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
    /*
     * The whole section is rooted: maplesu_l3.c puts init_module here with
     * __attribute__((section(".init.text"))), and do_one_initcall() reaches it
     * through this_module.init - a pointer, not a relocation, so the collector
     * cannot see the reference and would drop it. Measured: without this KEEP the
     * built module has cleanup_module and no init_module, which loads and then
     * calls nothing.
     */
    KEEP(*(.init.text))
    KEEP(*(.init.text.*))
  }

  .text : {
    /*
     * Roots: reached by pointer, never by relocation, so the collector cannot prove
     * them live on its own.
     */
    KEEP(*(.text.init_module))
    KEEP(*(.text.cleanup_module))
    KEEP(*(.text.maplesu_l3_pre))
    KEEP(*(.text.maplesu_avc_pre))
    KEEP(*(.text.maplesu_status_read_pre))
    KEEP(*(.text.maplesu_policy_control_pre))
    KEEP(*(.text.memcpy))
    KEEP(*(.text.memset))
    KEEP(*(.text.memmove))
    /*
     * Everything else follows relocations from those roots. NOT KEEP(): a rooted
     * wildcard disables collection entirely, which is how the first version of this
     * script ended up collecting nothing.
     */
    *(.text .text.*)
  }

  .rodata : {
    KEEP(*(.rodata.maplesu_l3_magic))
    *(.rodata .rodata.*)
    *(.rodata.str1.1)
  }

  .data : {
    *(.data .data.*)
  }

  .bss : {
    KEEP(*(.bss.maplesu_pool))
    *(.bss .bss.*)
    *(COMMON)
  }

  .note.GNU-stack : { *(.note.GNU-stack) }
  .comment : { *(.comment) }
  .llvm_addrsig : { *(.llvm_addrsig) }

  /DISCARD/ : {
    *(.eh_frame) *(.eh_frame_hdr) *(.note.GNU.property)
  }
}
