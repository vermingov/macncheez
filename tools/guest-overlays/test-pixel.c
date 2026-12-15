// SPDX-License-Identifier: GPL-3.0-or-later
#include "modules/Pixel.h"
extern int puts(const char *);
static long long number(CFDictionaryRef dict, CFStringRef key) {
    long long value;
    CFNumberRef n = CFDictionaryGetValue(dict, key);
    return n && CFNumberGetValue(n, kCFNumberSInt64Type, &value) ? value : -1;
}
int main(void) {
    unsigned types[] = {'BGRA', 'RGhA', '2vuy', '420f', '422v', 'y420'};
    if (CVPixelFormatDescriptionCreateWithPixelFormatType(0, 'TEST')) return 1;
    for (unsigned i = 0; i < sizeof(types)/sizeof(*types); i++) {
        unsigned type = types[i];
        CVBufferRef buffer = NULL;
        if (CVPixelBufferCreate(0, 16, 16, type, 0, &buffer)) return 2;
        CFDictionaryRef info = CVPixelFormatDescriptionCreateWithPixelFormatType(0, type);
        if (!info || number(info,kCVPixelFormatConstant) != type) return 3;
        if (number(info,kCVPixelFormatBitsPerComponent) != (i == 1 ? 16 : 8)) return 4;
        if (i < 3) {
            if (number(info,kCVPixelFormatBitsPerBlock) != (i == 1 ? 64 : 32) ||
                number(info,kCVPixelFormatBlockWidth) != (i == 2 ? 2 : 1)) return 5;
        } else if (number(info,kCVPixelFormatPlanes) != CVPixelBufferGetPlaneCount(buffer)) return 6;
        if (CFDictionaryGetValue(info,kCVPixelFormatContainsAlpha) != (i < 2 ? kCFBooleanTrue : kCFBooleanFalse)) return 7;
        if (CFDictionaryGetValue(info,kCVPixelFormatContainsYCbCr) != (i >= 2 ? kCFBooleanTrue : kCFBooleanFalse)) return 8;
        if (i >= 2 && CFDictionaryGetValue(info,kCVPixelFormatComponentRange) !=
            (i == 3 ? kCVPixelFormatComponentRange_FullRange : kCVPixelFormatComponentRange_VideoRange)) return 9;
        CFStringRef key = kCVPixelFormatConstant;
        if (CVBufferHasAttachment(buffer,key)) return 10;
        CVBufferSetAttachment(buffer,key,kCFBooleanFalse,i%2);
        if (!CVBufferHasAttachment(buffer,key)) return 11;
        CVBufferRemoveAttachment(buffer,key);
        if (CVBufferHasAttachment(buffer,key)) return 12;
        CFRelease(buffer);
        CFRelease(info);
    }
    puts("CoreVideo packed and planar format descriptions and attachment presence passed");
}
