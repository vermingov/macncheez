// SPDX-License-Identifier: GPL-3.0-or-later
#include "SampleBuffer.h"
#include "modules/PCM.h"
extern int puts(const char *);
extern void CFRelease(const void *);
extern int CMVideoFormatDescriptionCreate(const void *, unsigned, int, int,
                                          const void *, CMFormatDescriptionRef *);
extern unsigned CMFormatDescriptionGetMediaSubType(CMFormatDescriptionRef);

extern int CMSampleBufferCreateReady(CFAllocatorRef, CMBlockBufferRef,
                                     CMFormatDescriptionRef, long, long,
                                     const CMSampleTimingInfo *, long, const unsigned long *,
                                     CMSampleBufferRef *);
extern int checkPCM(CMFormatDescriptionRef, const AudioBufferList *, AudioBufferList *);
extern int CMAudioFormatDescriptionCreate(CFAllocatorRef, const AudioStreamBasicDescription *,
    size_t, const AudioChannelLayout *, size_t, const void *, const void *, CMFormatDescriptionRef *);
static int audio(int planar) {
  unsigned bpf = planar ? 2 : 4;
  AudioStreamBasicDescription format = {48000, 'lpcm', 12u | (planar ? 32u : 0u), bpf, 1, bpf, 2, 16, 0};
  AudioChannelLayout layout = {.mChannelLayoutTag = 0x650002};
  const unsigned char cookie[] = {0x12,0x10,0x34};
  CMFormatDescriptionRef description;
  if (CMAudioFormatDescriptionCreate(0, &format, sizeof(layout), &layout, sizeof(cookie), cookie, 0, &description))
    return 40;
  short data[] = {10,11,12,13,14,15,16,17}, dest[] = {-1,-1,-1,-1,-1};
  struct { unsigned count; AudioBuffer buffers[2]; } source = {
    planar ? 2u : 1u, {{planar ? 1u : 2u, 4*bpf, data}, {1,8,data+4}}
  }, target = {
    planar ? 2u : 1u, {{planar ? 1u : 2u, 2*bpf, dest}, {1,4,dest+2}}
  };
  int status = checkPCM(description, (AudioBufferList *)&source, (AudioBufferList *)&target);
  CFRelease(description);
  if (status) return status;
  const short interleaved[] = {12,13,14,15,-1}, planes[] = {11,12,15,16,-1};
  return __builtin_memcmp(dest, planar ? planes : interleaved, sizeof(dest)) ? 45 : 0;
}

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
  CMSampleTimingInfo timing = {{1, 25, 1, 0}, {47, 25, 1, 0}, {0}};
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
  if ((status = audio(0)) || (status = audio(1))) return status;
  puts("CoreMedia shared buffers, video, timing, readiness, attachments, channel layout and PCM ranges passed");
  return 0;
}
