// SPDX-License-Identifier: GPL-3.0-or-later
// Darwin x86-64 ABI for building just the session property paths of the
// pinned VideoToolbox sources. No host pthread types enter the guest.
#pragma once
#include "modules/Media.h"
#include <stdbool.h>
#define NULL ((void *)0)
#define CFSTR(x) ((CFStringRef)__builtin___CFStringMakeConstantString(x))
#define kCFAllocatorDefault NULL
typedef int int32_t;
typedef long long int64_t;
typedef unsigned OSType, CMVideoCodecType;
typedef long CFIndex;
typedef unsigned long CFTypeID;
typedef const void *CFTypeRef, *CFStringRef, *CFAllocatorRef, *CFDictionaryRef;
typedef void *CFMutableDictionaryRef, *CFMutableArrayRef, *VTSessionRef, *VTDecompressionSessionRef;
typedef void *VTCompressionOutputHandler, *VTCompressionOutputCallback, *CVPixelBufferPoolRef;
typedef void *CVPixelBufferRef, *dispatch_queue_t, *dispatch_semaphore_t, *CMVideoFormatDescriptionRef;
typedef struct OpaqueVTCompressionSession *VTCompressionSessionRef;
typedef struct { unsigned long isa, info; } CFRuntimeBase;
typedef struct { long signature; char opaque[56]; } pthread_mutex_t;
enum AVCodecID { GuestCodec = 0 };
typedef struct AVCodec AVCodec;
typedef struct AVCodecContext AVCodecContext;
typedef struct AVFrame AVFrame;
typedef struct AVPacket AVPacket;
enum {
    noErr = 0, kVTPropertyNotSupportedErr = -12900, kVTPropertyReadOnlyErr = -12901,
    kVTParameterErr = -12902, kVTInvalidSessionErr = -12903, kVTAllocationFailedErr = -12904,
    kCMVideoCodecType_HEVC = 'hvc1', kCFStringEncodingUTF8 = 0x08000100,
    kCFNumberSInt64Type = 4, kCFNumberFloat64Type = 6
};
extern int pthread_mutex_lock(pthread_mutex_t *), pthread_mutex_unlock(pthread_mutex_t *);
extern void *malloc(size_t);
extern void free(void *);
extern int strcmp(const char *, const char *), strncmp(const char *, const char *, size_t);
extern const char kCFTypeDictionaryKeyCallBacks, kCFTypeDictionaryValueCallBacks, kCFTypeArrayCallBacks;
extern const CFTypeRef kCFBooleanTrue, kCFBooleanFalse, kVTPropertySupportedValueListKey;
extern const CFStringRef kVTCompressionPropertyKey_RealTime, kVTCompressionPropertyKey_EncoderID;
extern const CFStringRef kVTCompressionPropertyKey_ExpectedFrameRate, kVTCompressionPropertyKey_MaximumRealTimeFrameRate;
extern CFTypeID CFGetTypeID(CFTypeRef), CFBooleanGetTypeID(void), CFNumberGetTypeID(void);
extern CFTypeID CFArrayGetTypeID(void), CFStringGetTypeID(void), CFDictionaryGetTypeID(void), CFDataGetTypeID(void);
extern unsigned char CFEqual(CFTypeRef, CFTypeRef), CFNumberGetValue(CFTypeRef, int, void *);
extern CFTypeRef CFNumberCreate(CFAllocatorRef, int, const void *), CFRetain(CFTypeRef);
extern void CFRelease(CFTypeRef);
extern unsigned char CFStringGetCString(CFStringRef, char *, CFIndex, unsigned);
extern CFStringRef CFStringCreateWithFormat(CFAllocatorRef, CFDictionaryRef, CFStringRef, ...);
extern CFStringRef CFStringCreateWithCString(CFAllocatorRef, const char *, unsigned);
extern CFMutableArrayRef CFArrayCreateMutable(CFAllocatorRef, CFIndex, const void *);
extern void CFArrayAppendValue(CFMutableArrayRef, CFTypeRef);
extern CFMutableDictionaryRef CFDictionaryCreateMutable(CFAllocatorRef, CFIndex, const void *, const void *);
extern CFDictionaryRef CFDictionaryCreate(CFAllocatorRef, const void **, const void **, CFIndex, const void *, const void *);
extern CFIndex CFDictionaryGetCount(CFDictionaryRef);
extern CFTypeRef CFDictionaryGetValue(CFDictionaryRef, CFTypeRef);
extern void CFDictionaryGetKeysAndValues(CFDictionaryRef, const void **, const void **);
extern void CFDictionarySetValue(CFMutableDictionaryRef, CFTypeRef, CFTypeRef);
extern void CFDictionaryRemoveValue(CFMutableDictionaryRef, CFTypeRef);
extern CFTypeID VTCompressionSessionGetTypeID(void), VTDecompressionSessionGetTypeID(void);
#define PROPERTY_API(prefix, suffix) \
    extern OSStatus prefix##SetProperty##suffix(VTSessionRef, CFStringRef, CFTypeRef); \
    extern OSStatus prefix##SetProperties##suffix(VTSessionRef, CFDictionaryRef); \
    extern OSStatus prefix##CopyProperty##suffix(VTSessionRef, CFStringRef, CFAllocatorRef, void *); \
    extern OSStatus prefix##CopySupportedPropertyDictionary##suffix(VTSessionRef, CFDictionaryRef *)
PROPERTY_API(VTDecompressionSession,);
PROPERTY_API(VTCompressionSession,Internal);
PROPERTY_API(VTSession,);
#undef PROPERTY_API
extern const CFStringRef kVTVideoEncoderList_EncoderID, kVTVideoEncoderSpecification_EncoderID;
extern const CFStringRef kVTCompressionPropertyKey_OutputBitDepth, kVTCompressionPropertyKey_PixelTransferProperties;
extern const CFStringRef kVTHDRMetadataInsertionMode_Auto, kVTProfileLevel_HEVC_Main42210_AutoLevel;
extern OSStatus VTCopyVideoEncoderList(CFDictionaryRef, CFTypeRef *);
extern CFIndex CFArrayGetCount(CFTypeRef);
extern CFTypeRef CFArrayGetValueAtIndex(CFTypeRef, CFIndex);
