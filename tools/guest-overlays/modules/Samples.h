// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "Block.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
typedef unsigned char Boolean;
typedef long CMItemCount;
typedef CVBufferRef CVImageBufferRef;
#pragma pack(push,4)
typedef struct { CMTime duration, presentationTimeStamp, decodeTimeStamp; } CMSampleTimingInfo;
#pragma pack(pop)
typedef OSStatus (*CMSampleBufferMakeDataReadyCallback)(CMSampleBufferRef, void *);
enum {
    kCMSampleBufferError_AllocationFailed = -12730,
    kCMSampleBufferError_RequiredParameterMissing = -12731,
    kCMSampleBufferError_AlreadyHasDataBuffer = -12732,
    kCMSampleBufferError_BufferNotReady = -12733,
    kCMSampleBufferError_InvalidEntryCount = -12738,
    kCMSampleBufferError_Invalidated = -12744,
    kCMSampleBufferError_DataFailed = -16750
};
extern OSStatus CMSampleBufferCreate(CFAllocatorRef, CMBlockBufferRef, Boolean,
    CMSampleBufferMakeDataReadyCallback, void *, CMFormatDescriptionRef, long, long,
    const CMSampleTimingInfo *, long, const size_t *, CMSampleBufferRef * __attribute__((cf_returns_retained)));
extern OSStatus CMSampleBufferCreateReadyWithImageBuffer(CFAllocatorRef, CVImageBufferRef,
    CMFormatDescriptionRef, const CMSampleTimingInfo *, CMSampleBufferRef * __attribute__((cf_returns_retained)));
extern OSStatus CMVideoFormatDescriptionCreateForImageBuffer(CFAllocatorRef, CVImageBufferRef,
    CMFormatDescriptionRef * __attribute__((cf_returns_retained)));
extern Boolean CMSampleBufferDataIsReady(CMSampleBufferRef);
extern OSStatus CMSampleBufferMakeDataReady(CMSampleBufferRef);
extern int sampleReadSyncFlag(CMSampleBufferRef, long);
extern void sampleWriteSyncFlag(CMSampleBufferRef, long, int);
extern OSStatus sampleResetReady(CMSampleBufferRef);
#ifdef __BLOCKS__
extern OSStatus sampleCreateWithHandler(CMBlockBufferRef, Boolean, CMFormatDescriptionRef,
    long, long, const CMSampleTimingInfo *, long, const size_t *,
    OSStatus (^handler)(CMSampleBufferRef _Nonnull), CMSampleBufferRef * __attribute__((cf_returns_retained)));
#endif
extern Boolean CMSampleBufferIsValid(CMSampleBufferRef sample);
extern OSStatus CMSampleBufferInvalidate(CMSampleBufferRef sample);
extern OSStatus CMSampleBufferSetDataBuffer(CMSampleBufferRef sample, CMBlockBufferRef data);
extern OSStatus CMSampleBufferSetDataReady(CMSampleBufferRef sample);
extern OSStatus CMSampleBufferSetDataFailed(CMSampleBufferRef sample, OSStatus error);
extern Boolean CMSampleBufferHasDataFailed(CMSampleBufferRef sample, OSStatus *error);
extern OSStatus CMSampleBufferCreateCopyWithNewTiming(CFAllocatorRef allocator, CMSampleBufferRef source,
    CMItemCount count, const CMSampleTimingInfo *timings, CMSampleBufferRef *out __attribute__((cf_returns_retained)));
