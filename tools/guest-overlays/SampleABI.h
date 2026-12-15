// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "modules/Samples.h"
#include <stddef.h>
#include <stdbool.h>
typedef struct { unsigned long isa, info; } CFRuntimeBase;
typedef void *CFMutableArrayRef, *CFMutableDictionaryRef;
typedef const void *CFArrayRef, *CFTypeRef, *CFDictionaryRef;
typedef struct { CFMutableDictionaryRef propagating, local; } CMAttachmentStore;
extern CFTypeRef CFRetain(CFTypeRef);
extern void CFRelease(CFTypeRef);
extern CFArrayRef CMSampleBufferGetSampleAttachmentsArray(CMSampleBufferRef, Boolean);
extern CFTypeRef CFArrayGetValueAtIndex(CFArrayRef, long);
extern void CFArraySetValueAtIndex(CFMutableArrayRef, long, CFTypeRef);
extern CFMutableDictionaryRef CFDictionaryCreateMutableCopy(CFAllocatorRef, long, CFDictionaryRef);
extern CFDictionaryRef CMCopyDictionaryOfAttachments(CFAllocatorRef, CFTypeRef, unsigned);
extern void CMSetAttachments(CFTypeRef, CFDictionaryRef, unsigned);
extern CFTypeRef CFDictionaryGetValue(CFDictionaryRef, CFTypeRef);
extern void CFDictionarySetValue(CFMutableDictionaryRef, CFTypeRef, CFTypeRef);
extern void CFDictionaryRemoveValue(CFMutableDictionaryRef, CFTypeRef);
extern const CFTypeRef kCMSampleAttachmentKey_NotSync, kCFBooleanTrue, kCFBooleanFalse;
extern CFTypeRef CMGetAttachment(CFTypeRef, CFTypeRef, unsigned *);
extern void CMSetAttachment(CFTypeRef, CFTypeRef, CFTypeRef, unsigned);
extern void CMRemoveAttachment(CFTypeRef, CFTypeRef);
