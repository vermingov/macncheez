// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stddef.h>
#include <stdint.h>
#include <string.h>

// The bitmaps have the same size, with a nonzero multiple of four
// bytes per row. Compare padding too. It can only enlarge the damage.
// The XOR reduction allows vector loads without requiring alignment.
static inline int sameRow(const unsigned char *a, const unsigned char *b, size_t stride) {
    uint32_t difference = 0;
    for (size_t i = 0; i < stride; i += 4) {
        uint32_t x, y;
        memcpy(&x, a + i, sizeof x);
        memcpy(&y, b + i, sizeof y);
        difference |= x ^ y;
    }
    return difference == 0;
}

// Return the smallest band covering all changed rows, in bottom-up
// view coordinates. The bitmap starts at the top. Zero means no change.
static inline size_t changedBand(const unsigned char *a, const unsigned char *b,
                                 size_t height, size_t stride, size_t *bottom) {
    size_t top = 0;
    while (top < height && sameRow(a + top * stride, b + top * stride, stride)) ++top;
    *bottom = 0;
    if (top == height) return 0;
    size_t end = height;
    while (end > top + 1 && sameRow(a + (end - 1) * stride, b + (end - 1) * stride, stride))
        --end;
    *bottom = height - end;
    return end - top;
}
