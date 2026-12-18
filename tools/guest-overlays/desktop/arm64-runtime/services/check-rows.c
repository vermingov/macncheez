// SPDX-License-Identifier: GPL-3.0-or-later
#include "SoftwareRows.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    size_t bottom;
    for (size_t stride = 4; stride <= 100; stride += 4) {
        for (size_t h = 1; h <= 12; ++h) {
            // Different alignments, with the final row right at the end.
            unsigned char *a = calloc(h * stride + 1, 1);
            unsigned char *b = calloc(h * stride + 3, 1);
            assert(a && b);
            assert(!changedBand(a + 1, b + 3, h, stride, &bottom));
            for (size_t i = 0; i < h * stride; ++i) {
                b[3 + i] = 0x80;
                assert(changedBand(a + 1, b + 3, h, stride, &bottom) == 1);
                assert(bottom == h - 1 - i / stride);
                // The same change on a second row must not cancel out.
                a[1 + i % stride] = 0x80;
                size_t rows = changedBand(a + 1, b + 3, h, stride, &bottom);
                assert(rows == (i < stride ? 0 : i / stride + 1));
                if (rows) assert(bottom + rows == h);
                a[1 + i % stride] = b[3 + i] = 0;
            }
            free(b);
            free(a);
        }
    }
    puts("PASS unchanged, unaligned, single and disjoint snapshot rows");
}
