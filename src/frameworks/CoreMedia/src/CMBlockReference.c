// SPDX-License-Identifier: GPL-3.0-or-later
#ifdef DARLING_STANDALONE_OVERLAY
#include "Block.h"
#include <stddef.h>
extern const void *CFRetain(const void *);
extern void CFRelease(const void *);
#else
#include <CoreMedia/CMBlockBuffer.h>
#endif

static void releaseSource(void *context, void *memory, size_t length) {
    CFRelease(context);
}

OSStatus CMBlockBufferCreateWithBufferReference(CFAllocatorRef allocator, CMBlockBufferRef source,
                                                size_t offset, size_t length, CMBlockBufferFlags flags,
                                                CMBlockBufferRef *out) {
    if (!out || !source) return kCMBlockBufferBadPointerParameterErr;
    *out = NULL;
    size_t total = CMBlockBufferGetDataLength(source);
    if (offset > total) return kCMBlockBufferBadOffsetParameterErr;
    if (length > total - offset) return kCMBlockBufferBadLengthParameterErr;
    if (!length && !(flags & kCMBlockBufferPermitEmptyReferenceFlag)) return kCMBlockBufferEmptyBBufErr;

    OSStatus status = CMBlockBufferAssureBlockMemory(source);
    if (status) return status;
    if (!length) {
        // A zero-size visible range still needs owned backing storage.
        return CMBlockBufferCreateWithMemoryBlock(allocator, NULL, 1, NULL, NULL, 0, 0, flags, out);
    }
    char *data = NULL;
    size_t available = 0;
    status = CMBlockBufferGetDataPointer(source, offset, &available, NULL, &data);
    if (status) return status;
    if ((flags & kCMBlockBufferAlwaysCopyDataFlag) || available < length) {
        CMBlockBufferRef copy = NULL;
        status = CMBlockBufferCreateWithMemoryBlock(allocator, NULL, length, NULL, NULL, 0, length,
                                                     flags | kCMBlockBufferAssureMemoryNowFlag, &copy);
        if (status) return status;
        char *destination = NULL;
        status = CMBlockBufferGetDataPointer(copy, 0, NULL, NULL, &destination);
        if (!status) status = CMBlockBufferCopyDataBytes(source, offset, length, destination);
        if (status) CFRelease(copy);
        else *out = copy;
        return status;
    }
    CMBlockBufferCustomBlockSource parent = {0, NULL, releaseSource, (void *)CFRetain(source)};
    status = CMBlockBufferCreateWithMemoryBlock(allocator, data, length, NULL, &parent, 0, length, flags, out);
    if (status) CFRelease(source);
    return status;
}
