// SPDX-License-Identifier: GPL-3.0-or-later
// /usr/lib/native exposes the host calling convention to Onyx2D. In that
// ABI the output pointers for the TIFF field getters follow the two fixed
// arguments in x2..x7. Darwin's variadic ABI reads them from the stack.
// Only pointer arguments are valid here. Internal libtiff calls continue
// to use the native Mach-O variadic convention throughout.
.text
.macro field_getter
.globl _$0
.p2align 2
_$0:
    .cfi_startproc
    sub sp, sp, #64
    stp x29, x30, [sp, #48]
    .cfi_def_cfa_offset 64
    .cfi_offset x29, -16
    .cfi_offset x30, -8
    add x29, sp, #48
    stp x2, x3, [sp]
    stp x4, x5, [sp, #16]
    stp x6, x7, [sp, #32]
    bl _$1
    ldp x29, x30, [sp, #48]
    add sp, sp, #64
    .cfi_def_cfa_offset 0
    ret
    .cfi_endproc
.endmacro

field_getter TIFFGetField, mcTIFFGetField
field_getter TIFFGetFieldDefaulted, mcTIFFGetFieldDefaulted
