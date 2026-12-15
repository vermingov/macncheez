// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "Media.h"
typedef const struct __CFAllocator *CFAllocatorRef;
typedef unsigned CMBlockBufferFlags;
enum { kCMBlockBufferBadOffsetParameterErr = -12703, kCMBlockBufferEmptyBBufErr = -12706,
       kCMBlockBufferAssureMemoryNowFlag = 1, kCMBlockBufferAlwaysCopyDataFlag = 2,
       kCMBlockBufferPermitEmptyReferenceFlag = 8 };
#pragma pack(push,4)
typedef struct {
    unsigned version;
    void *(*allocate)(void *, size_t);
    void (*release)(void *, void *, size_t);
    void *context;
} CMBlockBufferCustomBlockSource;
#pragma pack(pop)
extern OSStatus CMBlockBufferCreateWithMemoryBlock(CFAllocatorRef, void *, size_t, CFAllocatorRef,
    const CMBlockBufferCustomBlockSource *, size_t, size_t, CMBlockBufferFlags,
    CMBlockBufferRef * __attribute__((cf_returns_retained)));
extern OSStatus CMBlockBufferCreateWithBufferReference(CFAllocatorRef, CMBlockBufferRef, size_t, size_t,
    CMBlockBufferFlags, CMBlockBufferRef * __attribute__((cf_returns_retained)));
