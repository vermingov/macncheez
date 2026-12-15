// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "modules/Media.h"
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
typedef const void *CFAllocatorRef, *CFStringRef, *CFDataRef, *CFDictionaryRef;
typedef uint32_t CFStringEncoding;
typedef CMFormatDescriptionRef CMAudioFormatDescriptionRef, CMVideoFormatDescriptionRef;
#define CFSTR(x) __builtin___CFStringMakeConstantString(x)
#define CM_EXPORT extern
enum { kCMFormatDescriptionBridgeError_InvalidParameter = -12712 };
extern unsigned char CFEqual(const void *, const void *);
extern void CFRelease(const void *);
extern CFDataRef CFDataCreate(CFAllocatorRef, const uint8_t *, long);
extern CFDictionaryRef CFDictionaryCreate(CFAllocatorRef, const void **, const void **, long, const void *, const void *);
extern const char kCFTypeDictionaryKeyCallBacks, kCFTypeDictionaryValueCallBacks;
extern const CFStringRef kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms;
extern OSStatus CMVideoFormatDescriptionCreate(CFAllocatorRef, unsigned, int, int,
                                              CFDictionaryRef, CMFormatDescriptionRef *);
extern OSStatus CMAudioFormatDescriptionCreate(CFAllocatorRef, const AudioStreamBasicDescription *,
    size_t, const void *, size_t, const void *, CFDictionaryRef, CMFormatDescriptionRef *);
extern const void *CMAudioFormatDescriptionGetMagicCookie(CMFormatDescriptionRef, size_t *);
