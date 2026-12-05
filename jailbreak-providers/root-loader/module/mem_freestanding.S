/*
 * Freestanding mem* for a module that may not import them.
 *
 * -Oz makes clang legalise some aggregate copies into memset/memcpy calls even with
 * -fno-builtin: that flag governs library builtins, not the mid-end's own idiom
 * recognition. The module's import set is a hard gate - a fourth import means a
 * fourth CRC to pin and a fourth way to be refused - so an unlisted import aborts
 * the build, which is what happened.
 *
 * These are plain AAPCS64 implementations in .text. They carry no relocation, no
 * kernel symbol and no KCFI compare site, so they cost only their own bytes and
 * cannot fail to resolve. Linked first so they satisfy any reference the compiler
 * emitted in any translation unit.
 *
 * The kernel's memcpy IS exported here (__ksymtab_memcpy exists), but importing it
 * would need its CRC in __versions, and that value is not part of the contract.
 */
	.text
	.balign 16

/* void *memcpy(void *dst, const void *src, size_t n) */
	.globl memcpy
	.type memcpy, %function
memcpy:
	cbz x2, 2f
	subs x2, x2, #8
	b.lo 1f
0:	ldr x3, [x1], #8
	str x3, [x0], #8
	subs x2, x2, #8
	b.hs 0b
1:	adds x2, x2, #8
	b.eq 2f
3:	ldrb w3, [x1], #1
	strb w3, [x0], #1
	subs x2, x2, #1
	b.ne 3b
2:	ret
	.size memcpy, . - memcpy

/* void *memset(void *dst, int c, size_t n) */
	.globl memset
	.type memset, %function
memset:
	cbz x2, 22f
	and w1, w1, #0xff
	/* replicate the byte across 64 bits: x3 = c * 0x0101010101010101 */
	mov x3, x1
	orr x3, x1, x3, lsl #8
	orr x3, x1, x3, lsl #8
	orr x3, x1, x3, lsl #8
	orr x3, x1, x3, lsl #8
	orr x3, x1, x3, lsl #8
	orr x3, x1, x3, lsl #8
	orr x3, x1, x3, lsl #8
	subs x2, x2, #8
	b.lo 21f
20:	str x3, [x0], #8
	subs x2, x2, #8
	b.hs 20b
21:	adds x2, x2, #8
	b.eq 22f
23:	strb w1, [x0], #1
	subs x2, x2, #1
	b.ne 23b
22:	ret
	.size memset, . - memset

/* void *memmove(void *dst, const void *src, size_t n) */
	.globl memmove
	.type memmove, %function
memmove:
	cmp x0, x1
	b.eq 32f
	b.hi 40f
	b memcpy
40:	cbz x2, 32f
	add x0, x0, x2
	add x1, x1, x2
41:	ldrb w3, [x1, #-1]!
	strb w3, [x0, #-1]!
	subs x2, x2, #1
	b.ne 41b
32:	ret
	.size memmove, . - memmove

	.section .note.GNU-stack,"",@progbits
