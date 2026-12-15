// SPDX-License-Identifier: GPL-3.0-or-later
#ifdef DARLING_STANDALONE_OVERLAY
#include "SampleABI.h"
#else
#include <CoreMedia/CoreMedia.h>
#include <CoreFoundation/CFRuntime.h>
#include "CMAttachmentStore.h"
#endif
#include "CMSampleState.h"

Boolean CMSampleBufferIsValid(CMSampleBufferRef sample) {
    return sample && !sample->invalidated;
}

OSStatus CMSampleBufferInvalidate(CMSampleBufferRef sample) {
    if (!sample) return kCMSampleBufferError_RequiredParameterMissing;
    struct opaqueCMSampleBuffer *s = (struct opaqueCMSampleBuffer *)sample;
    s->invalidated = true;
    s->dataReady = false;
    s->makeDataReady = NULL;
    s->makeDataReadyRefcon = NULL;
    return 0;
}

OSStatus CMSampleBufferSetDataBuffer(CMSampleBufferRef sample, CMBlockBufferRef data) {
    if (!sample || !data) return kCMSampleBufferError_RequiredParameterMissing;
    if (sample->invalidated) return kCMSampleBufferError_Invalidated;
    if (sample->dataBuffer || sample->imageBuffer) return kCMSampleBufferError_AlreadyHasDataBuffer;
    ((struct opaqueCMSampleBuffer *)sample)->dataBuffer = (CMBlockBufferRef)CFRetain(data);
    return 0;
}

OSStatus CMSampleBufferSetDataReady(CMSampleBufferRef sample) {
    if (!sample) return kCMSampleBufferError_RequiredParameterMissing;
    if (sample->invalidated) return kCMSampleBufferError_Invalidated;
    if (sample->dataError) return kCMSampleBufferError_DataFailed;
    ((struct opaqueCMSampleBuffer *)sample)->dataReady = true;
    return 0;
}

OSStatus CMSampleBufferSetDataFailed(CMSampleBufferRef sample, OSStatus error) {
    if (!sample) return kCMSampleBufferError_RequiredParameterMissing;
    if (sample->invalidated) return kCMSampleBufferError_Invalidated;
    struct opaqueCMSampleBuffer *s = (struct opaqueCMSampleBuffer *)sample;
    s->dataReady = false;
    s->dataError = error ? error : kCMSampleBufferError_DataFailed;
    return 0;
}

Boolean CMSampleBufferHasDataFailed(CMSampleBufferRef sample, OSStatus *error) {
    if (!sample || !sample->dataError) return false;
    if (error) *error = sample->dataError;
    return true;
}

OSStatus CMSampleBufferMakeDataReady(CMSampleBufferRef sample) {
    if (!sample) return kCMSampleBufferError_RequiredParameterMissing;
    if (sample->invalidated) return kCMSampleBufferError_Invalidated;
    if (sample->dataError) return sample->dataError;
    if (sample->dataReady) return 0;
    if (!sample->makeDataReady) return kCMSampleBufferError_BufferNotReady;
    OSStatus status = sample->makeDataReady(sample, sample->makeDataReadyRefcon);
    return status ? status : CMSampleBufferSetDataReady(sample);
}

OSStatus CMSampleBufferCreateCopyWithNewTiming(CFAllocatorRef allocator, CMSampleBufferRef source,
    CMItemCount count, const CMSampleTimingInfo *timings, CMSampleBufferRef *out) {
    if (out) *out = NULL;
    if (!source || !out) return kCMSampleBufferError_RequiredParameterMissing;
    if (source->invalidated) return kCMSampleBufferError_Invalidated;
    if (count < 0 || (count > 1 && count != source->numSamples) || (count && !timings))
        return kCMSampleBufferError_InvalidEntryCount;
    OSStatus status = CMSampleBufferCreate(allocator, source->dataBuffer, source->dataReady,
        source->makeDataReady, source->makeDataReadyRefcon, source->formatDescription,
        source->numSamples, count, timings, source->numSizes, source->sizes, out);
    if (status) return status;
    struct opaqueCMSampleBuffer *copy = (struct opaqueCMSampleBuffer *)*out;
    copy->dataError = source->dataError;
    if (source->imageBuffer) copy->imageBuffer = (CVImageBufferRef)CFRetain(source->imageBuffer);
    if (source->attachments) {
        CFMutableArrayRef dest = (CFMutableArrayRef)CMSampleBufferGetSampleAttachmentsArray(copy, true);
        for (CMItemCount i = 0; i < source->numSamples; ++i) {
            CFMutableDictionaryRef item = CFDictionaryCreateMutableCopy(allocator, 0,
                CFArrayGetValueAtIndex(source->attachments, i));
            if (!item) {
                CFRelease(copy);
                *out = NULL;
                return kCMSampleBufferError_AllocationFailed;
            }
            CFArraySetValueAtIndex(dest, i, item);
            CFRelease(item);
        }
    }
    for (unsigned mode = 0; mode <= 1; ++mode) {
        CFDictionaryRef values = CMCopyDictionaryOfAttachments(allocator, source, mode);
        if (values) {
            CMSetAttachments(copy, values, mode);
            CFRelease(values);
        }
    }
    return 0;
}
