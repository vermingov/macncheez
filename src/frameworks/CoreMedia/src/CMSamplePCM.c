// SPDX-License-Identifier: GPL-3.0-or-later
#ifdef DARLING_STANDALONE_OVERLAY
#include "modules/PCM.h"
#include <stddef.h>
extern void CFRelease(const void *);
#else
#include <CoreMedia/CoreMedia.h>
#endif

typedef struct {
    unsigned channels, planes;
    size_t bytesPerFrame, planeBytes;
} PCMShape;

static OSStatus pcmShape(CMSampleBufferRef sample, PCMShape *shape) {
    if (!CMSampleBufferIsValid(sample)) return kCMSampleBufferError_Invalidated;
    const AudioStreamBasicDescription *format =
        CMAudioFormatDescriptionGetStreamBasicDescription(CMSampleBufferGetFormatDescription(sample));
    if (!format || format->mFormatID != 'lpcm' || !format->mBytesPerFrame || !format->mChannelsPerFrame)
        return kCMSampleBufferError_InvalidMediaFormat;
    shape->channels = format->mChannelsPerFrame;
    shape->planes = (format->mFormatFlags & (1u << 5)) ? shape->channels : 1;
    shape->bytesPerFrame = format->mBytesPerFrame;
    if (__builtin_mul_overflow((size_t)CMSampleBufferGetNumSamples(sample), shape->bytesPerFrame,
                               &shape->planeBytes) || shape->planeBytes > (size_t)-1 / shape->planes)
        return kCMSampleBufferError_InvalidSampleData;
    return 0;
}

static OSStatus checkList(const AudioBufferList *list, const PCMShape *shape, size_t bytes) {
    if (!list || list->mNumberBuffers != shape->planes) return kCMSampleBufferError_InvalidEntryCount;
    for (unsigned i = 0; i < shape->planes; ++i) {
        const AudioBuffer *buffer = &list->mBuffers[i];
        if (buffer->mNumberChannels != shape->channels / shape->planes || (!buffer->mData && bytes))
            return kCMSampleBufferError_InvalidSampleData;
        if (buffer->mDataByteSize < bytes) return kCMSampleBufferError_ArrayTooSmall;
    }
    return 0;
}

OSStatus CMSampleBufferSetDataBufferFromAudioBufferList(CMSampleBufferRef sample, CFAllocatorRef allocator,
    CFAllocatorRef blockAllocator, unsigned flags, const AudioBufferList *list) {
    PCMShape shape;
    OSStatus status = pcmShape(sample, &shape);
    if (status) return status;
    status = checkList(list, &shape, shape.planeBytes);
    if (status) return status;
    if (CMSampleBufferGetDataBuffer(sample)) return kCMSampleBufferError_AlreadyHasDataBuffer;
    size_t size = shape.planeBytes * shape.planes;
    CMBlockBufferRef block = NULL;
    status = CMBlockBufferCreateWithMemoryBlock(allocator, NULL, size, blockAllocator, NULL, 0, size,
                                                kCMBlockBufferAssureMemoryNowFlag, &block);
    if (status) return status;
    for (unsigned i = 0; !status && i < shape.planes; ++i)
        status = CMBlockBufferReplaceDataBytes(list->mBuffers[i].mData, block, i * shape.planeBytes,
                                               shape.planeBytes);
    if (!status) status = CMSampleBufferSetDataBuffer(sample, block);
    CFRelease(block);
    return status;
}

OSStatus CMSampleBufferCopyPCMDataIntoAudioBufferList(CMSampleBufferRef sample, int offset,
    int count, AudioBufferList *list) {
    PCMShape shape;
    OSStatus status = pcmShape(sample, &shape);
    if (status) return status;
    long samples = CMSampleBufferGetNumSamples(sample);
    if (offset < 0 || count < 0 || offset > samples || count > samples - offset)
        return kCMSampleBufferError_SampleIndexOutOfRange;
    size_t bytes = count * shape.bytesPerFrame;
    status = checkList(list, &shape, bytes);
    if (status || !bytes) return status;
    CMBlockBufferRef block = CMSampleBufferGetDataBuffer(sample);
    if (!block || !CMSampleBufferDataIsReady(sample)) return kCMSampleBufferError_BufferNotReady;
    if (CMBlockBufferGetDataLength(block) < shape.planeBytes * shape.planes)
        return kCMSampleBufferError_InvalidSampleData;
    for (unsigned i = 0; i < shape.planes; ++i) {
        AudioBuffer *dst = &list->mBuffers[i];
        status = CMBlockBufferCopyDataBytes(block, i * shape.planeBytes + offset * shape.bytesPerFrame,
                                            bytes, dst->mData);
        if (status) return status;
        dst->mDataByteSize = (unsigned)bytes;
    }
    return 0;
}
