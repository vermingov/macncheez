// SPDX-License-Identifier: GPL-3.0-or-later
#include <libunwind.h>
#include <stdio.h>
#include <stdint.h>

// Walk one ordinary frame, then a compiler-generated Swift async frame,
// then the caller whose saved FP includes Swift's context marker.
__attribute__((noinline)) static int walk(void) {
    unw_context_t context;
    unw_cursor_t cursor;
    if (unw_getcontext(&context) || unw_init_local(&cursor, &context)) return 1;
    for (unsigned step = 0; step < 3; ++step) {
        if (unw_step(&cursor) <= 0) return 2;
        unw_word_t sp, fp;
        if (unw_get_reg(&cursor, UNW_REG_SP, &sp) ||
            unw_get_reg(&cursor, UNW_ARM64_FP, &fp)) return 3;
        if (sp & (UINT64_C(1) << 60)) return 4;
        if (step == 1 && !(fp & (UINT64_C(1) << 60))) return 5;
    }
    return 0;
}

__attribute__((noinline, swiftasynccall))
void marked(void *context __attribute__((swift_async_context)), int *result) {
    *result = walk();
}

__attribute__((noinline)) static int caller(void) {
    int result = 6;
    marked(NULL, &result);
    return result;
}

int main(void) {
    int result = caller();
    if (!result) fprintf(stderr, "PASS unwind through a Swift async frame\n");
    return result;
}
