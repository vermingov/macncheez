// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
typedef struct __attribute__((objc_bridge(id))) CGImage *CGImageRef;
typedef enum __attribute__((enum_extensibility(open))) CGImagePropertyOrientation : unsigned int {
    kCGImagePropertyOrientationUp = 1, kCGImagePropertyOrientationUpMirrored,
    kCGImagePropertyOrientationDown, kCGImagePropertyOrientationDownMirrored,
    kCGImagePropertyOrientationLeftMirrored, kCGImagePropertyOrientationRight,
    kCGImagePropertyOrientationRightMirrored, kCGImagePropertyOrientationLeft
} CGImagePropertyOrientation;

#pragma clang assume_nonnull begin
CGImageRef _Nullable mcCopyImage(const char *path) __attribute__((cf_returns_retained));
typedef void (^MCBarcodeSink)(const unsigned char *, unsigned long);
_Bool mcScanQR(CGImageRef image, MCBarcodeSink emit);
#pragma clang assume_nonnull end
