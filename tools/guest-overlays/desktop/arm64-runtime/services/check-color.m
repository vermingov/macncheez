// SPDX-License-Identifier: GPL-3.0-or-later
#include <CoreGraphics/CoreGraphics.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <time.h>

enum Pattern { Ramp, Noise, Edit, OpaqueNoise, BytePairs, DirectPairs };

static int render(enum Pattern mode, int width, int height, CFStringRef space) {
    CGColorSpaceRef src = CGColorSpaceCreateWithName(space);
    CGColorSpaceRef dst = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    const size_t size = (size_t)width * height * 4;
    unsigned char *data = malloc(size), *out = calloc(size, 1);
    if (!src || !dst || !data || !out) return 1;
    unsigned seed = 169;
    for (size_t i = 0; i < size; i += 4) {
        seed = seed * 1664525u + 1013904223u;
        unsigned v = (i / 4) % width;
        unsigned a = (mode == Ramp || mode == OpaqueNoise) ? 255 : (seed >> 24);
        data[i + 3] = a;
        for (int j = 0; j < 3; j++) {
            unsigned c = mode == Ramp ? v * (j + 1) : seed >> (8 * j);
            data[i + j] = (c & 255) * a / 255;
        }
    }
    if (mode == BytePairs || mode == DirectPairs) {
        // Each alpha value sees every legal component, with the other
        // channels changing between passes. Exercise RGBA and direct BGRA.
        for (size_t i = 0; i < size / 4; i++) {
            unsigned a = (i >> 8) & 255;
            unsigned c = (i & 255) % (a + 1);
            unsigned pass = i >> 16;
            data[4 * i] = c;
            data[4 * i + 1] = (c + 47 * pass) % (a + 1);
            data[4 * i + 2] = (pass & 1) ? a - c : c;
            data[4 * i + 3] = a;
        }
    }
    if (mode == Edit) {
        // A single changed row must invalidate its previous output.
        size_t mid = (size_t)(height / 2) * width * 4;
        data[mid] = data[mid + 3] = 255;
        data[mid + 1] = data[mid + 2] = 0;
    }
    CGDataProviderRef provider = CGDataProviderCreateWithData(NULL, data, size, NULL);
    CGImageRef image = CGImageCreate(width, height, 8, 32, width * 4, src,
        mode == DirectPairs ? kCGBitmapByteOrder32Little | kCGImageAlphaPremultipliedFirst
                            : kCGImageAlphaPremultipliedLast, provider, NULL, false, kCGRenderingIntentDefault);
    CGContextRef context = CGBitmapContextCreate(out, width, height, 8, width * 4, dst,
        kCGImageAlphaPremultipliedLast);
    if (!image || !context) return 2;
    CGContextSetBlendMode(context, kCGBlendModeCopy);
    clock_t start = clock();
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
    double ms = 1000. * (clock() - start) / CLOCKS_PER_SEC;
    int variation = 0;
    for (size_t i = 4; i < size; i += 4) variation |= out[i] ^ out[0];
    if (!variation || fwrite(out, 1, size, stdout) != size) return 3;
    fprintf(stderr, "PASS converted %u %dx%d %.2f ms\n", mode, width, height, ms);
    CGContextRelease(context);
    CGImageRelease(image);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(dst);
    CGColorSpaceRelease(src);
    free(data);
    free(out);
    return 0;
}

int main(void) {
    if (render(Ramp, 31, 33, kCGColorSpaceGenericRGB)) return 1;
    if (render(Noise, 1230, 1230, kCGColorSpaceLinearSRGB)) return 2;
    if (render(Noise, 1230, 1230, kCGColorSpaceLinearSRGB)) return 3;
    if (render(Edit, 1230, 1230, kCGColorSpaceLinearSRGB)) return 4;
    if (render(Edit, 1230, 1230, kCGColorSpaceDisplayP3)) return 5;
    if (render(OpaqueNoise, 511, 251, kCGColorSpaceGenericRGB)) return 6;
    if (render(Ramp, 511, 251, kCGColorSpaceGenericRGB)) return 7;
    if (render(BytePairs, 256, 1024, kCGColorSpaceLinearSRGB)) return 8;
    if (render(DirectPairs, 256, 1024, kCGColorSpaceLinearSRGB)) return 9;
    return render(DirectPairs, 256, 1024, kCGColorSpaceLinearSRGB);
}
