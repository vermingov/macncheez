// SPDX-License-Identifier: GPL-3.0-or-later
#ifdef DARLING_STANDALONE_OVERLAY
#include "Media.h"
#else
#include <CoreMedia/CMBlockBuffer.h>
#endif

OSStatus CMBlockBufferReplaceDataBytes(const void *source, CMBlockBufferRef buffer,
                                      size_t offset, size_t length) {
  if (!source || !buffer)
    return kCMBlockBufferBadPointerParameterErr;
  size_t total = CMBlockBufferGetDataLength(buffer);
  if (offset > total || length > total - offset)
    return kCMBlockBufferBadLengthParameterErr;
  if (!length)
    return kCMBlockBufferNoErr;

  OSStatus status = CMBlockBufferAssureBlockMemory(buffer);
  if (status)
    return status;
  const unsigned char *bytes = source;
  while (length) {
    char *destination = 0;
    size_t available = 0;
    status = CMBlockBufferGetDataPointer(buffer, offset, &available, 0, &destination);
    if (status)
      return status;
    if (!destination || !available)
      return kCMBlockBufferBadLengthParameterErr;

    // GetDataPointer guarantees this many contiguous bytes starting at offset.
    // The source is required by the API to span the caller's full byte count.
    size_t count = available < length ? available : length;
    __builtin_memmove(destination, bytes, count);
    bytes += count;
    offset += count;
    length -= count;
  }
  return kCMBlockBufferNoErr;
}
