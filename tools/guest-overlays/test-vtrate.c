// SPDX-License-Identifier: GPL-3.0-or-later
#include "VTPropertiesABI.h"
extern int puts(const char *);
extern OSStatus VTCompressionSessionCreate(CFAllocatorRef, int, int, unsigned, CFDictionaryRef,
    CFDictionaryRef, CFAllocatorRef, VTCompressionOutputCallback, void *, VTCompressionSessionRef *);
extern void VTCompressionSessionInvalidate(VTCompressionSessionRef);

static double readRate(VTSessionRef session, CFStringRef key) {
    CFTypeRef number = NULL;
    double rate = -1;
    if (!VTSessionCopyProperty(session, key, NULL, &number) && number) {
        CFNumberGetValue(number, kCFNumberFloat64Type, &rate);
        CFRelease(number);
    }
    return rate;
}

int main(void) {
    VTCompressionSessionRef session;
    if (VTCompressionSessionCreate(0, 64, 64, 'avc1', 0, 0, 0, 0, 0, &session)) return 1;
    CFStringRef peak = kVTCompressionPropertyKey_MaximumRealTimeFrameRate;
    CFStringRef real = kVTCompressionPropertyKey_RealTime;
    CFDictionaryRef supported = NULL;
    if (VTSessionCopySupportedPropertyDictionary(session, &supported) ||
        !CFDictionaryGetValue(supported, peak)) return 2;
    CFRelease(supported);
    if (readRate(session, peak) != 0) return 3;
    double fps = 59.94;
    CFTypeRef number = CFNumberCreate(0, kCFNumberFloat64Type, &fps);
    if (VTSessionSetProperty(session, peak, number) != kVTParameterErr) return 4;
    CFTypeRef keys[] = {peak, real}, values[] = {number, kCFBooleanTrue};
    CFDictionaryRef options = CFDictionaryCreate(0, keys, values, 2, &kCFTypeDictionaryKeyCallBacks,
                                                &kCFTypeDictionaryValueCallBacks);
    if (VTSessionSetProperties(session, options)) return 5;
    CFRelease(options);
    CFRelease(number);
    if (readRate(session, peak) != fps || readRate(session, kVTCompressionPropertyKey_ExpectedFrameRate) != 30)
        return 6;
    if (VTSessionSetProperty(session, peak, kCFBooleanTrue) != kVTParameterErr) return 7;
    if (VTSessionSetProperty(session, real, kCFBooleanFalse) || readRate(session, peak) != 0) return 8;
    VTCompressionSessionInvalidate(session);
    CFRelease(session);
    puts("VideoToolbox tracked peak real-time frame rate separately from average H.264 rate");
}
