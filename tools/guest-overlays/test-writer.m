// SPDX-License-Identifier: GPL-3.0-or-later
#import "WriterABI.h"
#import <AVFoundation/AVMetadataItemCommon.h>
#import <AVFoundation/AVMutableMetadataItemCommon.h>
#import <AVFoundation/AVAssetWriterInputMediaDataLocation.h>

typedef struct { CMTime duration, pts, dts; } Timing;
extern void CFRelease(const void *);
extern int CMAudioFormatDescriptionCreate(const void *, const AudioStreamBasicDescription *,
    size_t, const void *, size_t, const void *, const void *, CMFormatDescriptionRef *);
extern int CMBlockBufferCreateWithMemoryBlock(const void *, void *, size_t, const void *,
    const void *, size_t, size_t, unsigned, CMBlockBufferRef *);
extern int CMSampleBufferCreateReady(const void *, CMBlockBufferRef, CMFormatDescriptionRef,
    long, long, const Timing *, long, const size_t *, CMSampleBufferRef *);
extern int puts(const char *);
extern void NSLog(NSString *, ...);

static int append(AVAssetWriterInput *input, CMFormatDescriptionRef format,
                  const unsigned char *data, size_t length, int frame) {
  CMBlockBufferRef block = 0;
  if (CMBlockBufferCreateWithMemoryBlock(0, 0, length, 0, 0, 0, length, 1, &block))
    return 1;
  CMTime time = {frame * 1024, 48000, 1, 0};
  Timing timing = {{1024, 48000, 1, 0}, time, time};
  CMSampleBufferRef sample = 0;
  int status = CMBlockBufferReplaceDataBytes(data, block, 0, length);
  if (!status)
    status = CMSampleBufferCreateReady(0, block, format, 1, 1, &timing, 1, &length, &sample);
  CFRelease(block);
  if (status || !sample)
    return 2;
  BOOL ok = [input appendSampleBuffer:sample];
  CFRelease(sample);
  return ok ? 0 : 3;
}

int main(int argc, char **argv) {
  if (argc != 3)
    return 1;
  @autoreleasepool {
    NSString *path = [NSString stringWithUTF8String:argv[2]];
    NSData *frames = [NSData dataWithContentsOfFile:[NSString stringWithUTF8String:argv[1]]];
    if (!frames.length)
      return 2;
    NSError *error = 0;
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:[NSURL fileURLWithPath:path]
                                                     fileType:AVFileTypeMPEG4 error:&error];
    if (!writer)
      return 3;
    AVAssetWriterInput *active = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:0];
    AVAssetWriterInput *sparse = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeAudio outputSettings:0];
    if (![active.mediaDataLocation isEqualToString:AVAssetWriterInputMediaDataLocationInterleavedWithMainMediaData]) return 11;
    sparse.mediaDataLocation = AVAssetWriterInputMediaDataLocationSparselyInterleavedWithMainMediaData;
    if (![sparse.mediaDataLocation isEqualToString:AVAssetWriterInputMediaDataLocationSparselyInterleavedWithMainMediaData]) return 12;
    AVMutableMetadataItem *title = [AVMutableMetadataItem new];
    title.identifier = AVMetadataCommonIdentifierTitle;
    title.value = @"Sparse AAC";
    AVMutableMetadataItem *description = [AVMutableMetadataItem new];
    description.keySpace = AVMetadataKeySpaceCommon;
    description.key = AVMetadataCommonKeyDescription;
    description.value = @"Two tracks — 48 kHz";
    if (![title.commonKey isEqualToString:AVMetadataCommonKeyTitle] ||
        ![description.identifier isEqualToString:AVMetadataCommonIdentifierDescription])
      return 13;
    writer.metadata = @[title, description];
    [writer addInput:active];
    [writer addInput:sparse];
    if (![writer startWriting]) {
      NSLog(@"Writer start failed %@", writer.error);
      return 4;
    }
    [writer startSessionAtSourceTime:(CMTime){0,48000,1,0}];
    // MPEG-4 AAC LC, mono at 48 kHz. The tag and length precede AudioSpecificConfig.
    const unsigned char cookie[] = {5, 2, 0x11, 0x88};
    AudioStreamBasicDescription asbd = {.mSampleRate=48000, .mFormatID='aac ',
        .mFramesPerPacket=1024, .mChannelsPerFrame=1};
    CMFormatDescriptionRef format = 0;
    if (CMAudioFormatDescriptionCreate(0, &asbd, 0, 0, sizeof(cookie), cookie, 0, &format))
      return 5;
    const unsigned char *data = frames.bytes;
    size_t offset = 0;
    for (int i = 0; i < 320; ++i) {
      // The test generator emits complete ADTS frames without CRC.
      if (frames.length - offset < 7)
        return 6;
      const unsigned char *adts = data + offset;
      size_t size = ((adts[3] & 3) << 11) | (adts[4] << 3) | (adts[5] >> 5);
      if (adts[0] != 255 || (adts[1] & 0xf1) != 0xf1 || size <= 7 || size > frames.length - offset)
        return 7;
      if (append(active, format, adts + 7, size - 7, i) ||
          ((i == 0 || i == 319) && append(sparse, format, adts + 7, size - 7, i))) {
        NSLog(@"Append failed %@", writer.error);
        return 8;
      }
      if (i == 315 && [NSData dataWithContentsOfFile:path].length < 65536) {
        [writer cancelWriting];
        return 9;
      }
      offset += size;
      if (offset == frames.length)
        offset = 0;
    }
    CFRelease(format);
    [active markAsFinished];
    [sparse markAsFinished];
    if (![writer finishWriting])
      return 10;
    puts("Active AAC track progressed during sparse track gap");
  }
  return 0;
}
