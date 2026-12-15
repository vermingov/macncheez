// SPDX-License-Identifier: GPL-3.0-or-later
#include "SampleBuffer.h"
#include "modules/Block.h"
typedef struct {
  CMTime duration, presentation, decode;
} Timing;
extern int puts(const char *);
extern void CFRelease(const void *);
extern int CMVideoFormatDescriptionCreate(const void *, unsigned, int, int,
                                          const void *, CMFormatDescriptionRef *);
extern unsigned CMFormatDescriptionGetMediaSubType(CMFormatDescriptionRef);

extern int CMSampleBufferCreateReady(const void *, CMBlockBufferRef,
                                     CMFormatDescriptionRef, long, long,
                                     const Timing *, long, const unsigned long *,
                                     CMSampleBufferRef *);

extern int checkMediaFormat(CMSampleBufferRef);
extern int checkBlock(CMBlockBufferRef);
extern int checkSamples(CVBufferRef);
extern int CVPixelBufferCreate(const void *, size_t, size_t, unsigned, const void *, CVBufferRef *);
int main(void) {
  CMSampleBufferRef sample = 0;
  CMBlockBufferRef block = 0;
  CMFormatDescriptionRef format = 0;
  if (CMSampleBufferCreateReady(0, 0, 0, 0, 0, 0, 0, 0, &sample))
    return 1;
  if (numberOfSamples(sample) || dataBuffer(sample) || imageBuffer(sample) ||
      formatDescription(sample) || presentationTime(sample).flags)
    return 2;
  CFRelease(sample);

  if (CMVideoFormatDescriptionCreate(0, 'avc1', 640, 480, 0, &format))
    return 3;
  if (CMBlockBufferCreateWithMemoryBlock(0, 0, 24, 0, 0, 0, 24, 0, &block))
    return 4;
  unsigned char initial[24] = {23};
  if (CMBlockBufferReplaceDataBytes(initial, block, 0, 24) ||
      CMBlockBufferReplaceDataBytes(initial, block, 24, 0) ||
      CMBlockBufferReplaceDataBytes(0, block, 0, 1) != kCMBlockBufferBadPointerParameterErr ||
      CMBlockBufferReplaceDataBytes(initial, block, 23, 2) != kCMBlockBufferBadLengthParameterErr ||
      CMBlockBufferReplaceDataBytes(initial, block, (size_t)-1, 1) != kCMBlockBufferBadLengthParameterErr)
    return 18;
  Timing timing = {{1, 25, 1, 0}, {47, 25, 1, 0}, {0}};
  unsigned long size = 8;
  if (CMSampleBufferCreateReady(0, block, format, 3, 1, &timing, 1, &size, &sample))
    return 5;
  int status = checkMediaFormat(sample);
  if (!status) status = checkBlock(block);
  CVBufferRef pixel = 0;
  if (CVPixelBufferCreate(0, 40, 24, 'BGRA', 0, &pixel)) return 30;
  if (!status) status = checkSamples(pixel);
  CFRelease(pixel);
  if (status) return status;
  unsigned char actual[24];
  if (CMBlockBufferCopyDataBytes(block, 0, 24, actual))
    return 19;
  initial[4] = 3;
  initial[5] = 5;
  initial[6] = 7;
  if (__builtin_memcmp(initial, actual, sizeof(initial)))
    return 20;
  CFRelease(block);
  CFRelease(format);
  CMTime pts = presentationTime(sample), span = duration(sample);
  if (numberOfSamples(sample) != 3 || pts.value != 47 || pts.timescale != 25 ||
      pts.flags != 1 || pts.epoch || span.value != 3 || span.timescale != 25)
    return 6;
  CMBlockBufferRef result = dataBuffer(sample);
  CMFormatDescriptionRef description = formatDescription(sample);
  if (imageBuffer(sample) || result != block || description != format)
    return 7;
  CFRelease(sample);
  if (CMBlockBufferGetDataLength(result) != 24 ||
      CMFormatDescriptionGetMediaSubType(description) != 'avc1')
    return 8;
  CFRelease(result);
  CFRelease(description);
  puts("CoreMedia Swift slices, byte replacement, flags, format, timing and ownership passed");
  return 0;
}
