// SPDX-License-Identifier: GPL-3.0-or-later
#include "GuestVision.h"
#include <quirc.h>
#include <stdlib.h>
#include <string.h>

// The bridge uses the LP64 CoreGraphics and ImageIO entry points in Cocotron.
typedef struct { double x, y, width, height; } BitmapRect;
extern void *CFURLCreateFromFileSystemRepresentation(void *, const unsigned char *, long, unsigned char);
extern void CFRelease(const void *);
extern void *CGImageSourceCreateWithURL(void *, const void *);
extern CGImageRef CGImageSourceCreateImageAtIndex(void *, size_t, const void *);
extern size_t CGImageGetWidth(CGImageRef), CGImageGetHeight(CGImageRef);
extern void *CGColorSpaceCreateDeviceRGB(void);
extern void CGColorSpaceRelease(void *);
extern void *CGBitmapContextCreate(void *, size_t, size_t, size_t, size_t, void *, unsigned);
extern void CGContextDrawImage(void *, BitmapRect, CGImageRef);
extern void CGContextRelease(void *);

CGImageRef mcCopyImage(const char *path) {
    void *url = CFURLCreateFromFileSystemRepresentation(NULL, (const unsigned char *)path, strlen(path), 0);
    if (!url) return NULL;
    void *source = CGImageSourceCreateWithURL(url, NULL);
    CFRelease(url);
    if (!source) return NULL;
    CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
    CFRelease(source);
    return image;
}

_Bool mcScanQR(CGImageRef image, MCBarcodeSink emit) {
    size_t width = CGImageGetWidth(image), height = CGImageGetHeight(image);
    // Bound the allocation, row stride and quirc's signed pixel count.
    if (!width || !height || width > 16384 || height > 16384 || width * height > 24000000)
        return 0;
    struct quirc *qr = quirc_new();
    if (!qr) return 0;
    _Bool ok = 0;
    unsigned char *rgba = malloc(width * height * 4);
    if (!rgba || quirc_resize(qr, (int)width, (int)height) < 0) goto out;
    void *space = CGColorSpaceCreateDeviceRGB();
    if (!space) goto out;
    memset(rgba, 255, width * height * 4);
    // 32-bit big endian, premultiplied last, with a white background.
    void *context = CGBitmapContextCreate(rgba, width, height, 8, 4 * width, space, 0x4001);
    CGColorSpaceRelease(space);
    if (!context) goto out;
    CGContextDrawImage(context, (BitmapRect){0, 0, width, height}, image);
    CGContextRelease(context);
    unsigned char *gray = quirc_begin(qr, NULL, NULL);
    for (size_t i = 0; i < width * height; i++) {
        unsigned char *pixel = rgba + i * 4;
        gray[i] = (77 * pixel[0] + 150 * pixel[1] + 29 * pixel[2]) >> 8;
    }
    quirc_end(qr);
    for (int i = 0; i < quirc_count(qr); i++) {
        struct quirc_code code;
        struct quirc_data data;
        quirc_extract(qr, i, &code);
        if (quirc_decode(&code, &data)) {
            quirc_flip(&code);
            if (quirc_decode(&code, &data)) continue;
        }
        emit(data.payload, data.payload_len);
    }
    ok = 1;
out:
    free(rgba);
    quirc_destroy(qr);
    return ok;
}
