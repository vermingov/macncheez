// SPDX-License-Identifier: GPL-3.0-or-later
#ifdef DARLING_STANDALONE_OVERLAY
#include "modules/Pixel.h"
#else
#include "CVInternal.h"
#endif

Boolean CVBufferHasAttachment(CVBufferRef buffer, CFStringRef key)
{
    return CVBufferGetAttachment(buffer, key, NULL) != NULL;
}

#ifdef DARLING_STANDALONE_OVERLAY
// Only the older overlay target lacks the native pixel format registry.
#include "CVFormatTable.h"

static Boolean setNumber(CFAllocatorRef allocator, CFMutableDictionaryRef info,
                         CFStringRef key, long long value)
{
    CFNumberRef number = CFNumberCreate(allocator, kCFNumberSInt64Type, &value);
    if (!number) return false;
    CFDictionarySetValue(info, key, number);
    CFRelease(number);
    return true;
}

CFDictionaryRef CVPixelFormatDescriptionCreateWithPixelFormatType(CFAllocatorRef allocator, OSType type)
{
    const struct __CVFormat *format = formatForType(type);
    if (!format) return NULL;
    CFMutableDictionaryRef info = CFDictionaryCreateMutable(allocator, 0,
        &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    if (!info) return NULL;

    Boolean packed422 = type == '2vuy' || type == 'yuvs';
    Boolean yuv = packed422 || format->planeCount > 0;
    Boolean gray = type == 'L008';
    Boolean rgb = !gray && !yuv && type != 8;
    Boolean alpha = rgb && format->bytesPerElement[0] >= 4;
    CFDictionarySetValue(info, kCVPixelFormatContainsAlpha, alpha ? kCFBooleanTrue : kCFBooleanFalse);
    CFDictionarySetValue(info, kCVPixelFormatContainsGrayscale, gray ? kCFBooleanTrue : kCFBooleanFalse);
    CFDictionarySetValue(info, kCVPixelFormatContainsRGB, rgb ? kCFBooleanTrue : kCFBooleanFalse);
    CFDictionarySetValue(info, kCVPixelFormatContainsYCbCr, yuv ? kCFBooleanTrue : kCFBooleanFalse);
    CFDictionarySetValue(info, kCVPixelFormatContainsSenselArray, kCFBooleanFalse);
    if (yuv)
        CFDictionarySetValue(info, kCVPixelFormatComponentRange, type == '420f' || type == '422f'
            ? kCVPixelFormatComponentRange_FullRange : kCVPixelFormatComponentRange_VideoRange);

    unsigned width = packed422 ? 2 : 1;
    if (!setNumber(allocator, info, kCVPixelFormatConstant, type) ||
        !setNumber(allocator, info, kCVPixelFormatBitsPerComponent, type == 'RGhA' ? 16 : 8) ||
        (format->planeCount ?
            !setNumber(allocator, info, kCVPixelFormatPlanes, format->planeCount) :
            (!setNumber(allocator, info, kCVPixelFormatBlockWidth, width) ||
             !setNumber(allocator, info, kCVPixelFormatBlockHeight, 1) ||
             !setNumber(allocator, info, kCVPixelFormatBitsPerBlock, 8 * width * format->bytesPerElement[0])))) {
        CFRelease(info);
        return NULL;
    }
    return info;
}
#endif
