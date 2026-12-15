// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include <stddef.h>
#include <stdbool.h>
typedef unsigned OSType;
typedef unsigned char Boolean;
typedef const void *CFStringRef, *CFAllocatorRef, *CFDictionaryRef, *CFNumberRef;
typedef void *CFMutableDictionaryRef, *CVBufferRef;
enum { kCFNumberSInt64Type = 4, kMaxPlanes = 3 };
extern CFNumberRef CFNumberCreate(CFAllocatorRef, long, const void *);
extern Boolean CFNumberGetValue(CFNumberRef, long, void *);
extern CFMutableDictionaryRef CFDictionaryCreateMutable(CFAllocatorRef, long, const void *, const void *);
extern void CFDictionarySetValue(CFMutableDictionaryRef, const void *, const void *);
extern const void *CFDictionaryGetValue(CFDictionaryRef, const void *);
extern void CFRelease(const void *);
extern const char kCFTypeDictionaryKeyCallBacks, kCFTypeDictionaryValueCallBacks;
extern const void *const kCFBooleanTrue, *const kCFBooleanFalse;
extern const CFStringRef kCVPixelFormatConstant, kCVPixelFormatBitsPerBlock, kCVPixelFormatBitsPerComponent,
    kCVPixelFormatBlockHeight, kCVPixelFormatBlockWidth, kCVPixelFormatContainsAlpha,
    kCVPixelFormatContainsRGB, kCVPixelFormatContainsGrayscale, kCVPixelFormatContainsYCbCr,
    kCVPixelFormatContainsSenselArray, kCVPixelFormatComponentRange, kCVPixelFormatPlanes,
    kCVPixelFormatComponentRange_FullRange, kCVPixelFormatComponentRange_VideoRange;
extern int CVPixelBufferCreate(CFAllocatorRef, size_t, size_t, OSType, CFDictionaryRef, CVBufferRef *);
extern size_t CVPixelBufferGetPlaneCount(CVBufferRef);
extern const void *CVBufferGetAttachment(CVBufferRef, CFStringRef, unsigned *);
extern void CVBufferSetAttachment(CVBufferRef, CFStringRef, const void *, unsigned);
extern void CVBufferRemoveAttachment(CVBufferRef, CFStringRef);
extern Boolean CVBufferHasAttachment(CVBufferRef, CFStringRef);
extern CFDictionaryRef CVPixelFormatDescriptionCreateWithPixelFormatType(CFAllocatorRef, OSType);
