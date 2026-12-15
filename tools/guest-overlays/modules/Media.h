// SPDX-License-Identifier: GPL-3.0-or-later
// Public CoreMedia ABI declarations used by the standalone x86-64 build.
#pragma once
typedef const struct opaqueCMSampleBuffer *CMSampleBufferRef;
typedef const struct opaqueCMBlockBuffer *CMBlockBufferRef;
typedef const struct opaqueCMFormatDescription *CMFormatDescriptionRef;
typedef struct __CVBuffer *CVBufferRef;
typedef struct {
  long long value;
  int timescale;
  unsigned flags;
  long long epoch;
} CMTime;
typedef struct AudioStreamBasicDescription {
  double mSampleRate;
  unsigned mFormatID, mFormatFlags, mBytesPerPacket, mFramesPerPacket;
  unsigned mBytesPerFrame, mChannelsPerFrame, mBitsPerChannel, mReserved;
} AudioStreamBasicDescription;
enum { kCMMediaType_Video = 'vide', kCMMediaType_Audio = 'soun' };

extern long CMSampleBufferGetNumSamples(CMSampleBufferRef);
extern CMTime CMSampleBufferGetDuration(CMSampleBufferRef);
extern CMTime CMSampleBufferGetPresentationTimeStamp(CMSampleBufferRef);
extern CMBlockBufferRef CMSampleBufferGetDataBuffer(CMSampleBufferRef)
    __attribute__((cf_returns_not_retained));
extern CVBufferRef CMSampleBufferGetImageBuffer(CMSampleBufferRef)
    __attribute__((cf_returns_not_retained));
extern CMFormatDescriptionRef CMSampleBufferGetFormatDescription(CMSampleBufferRef)
    __attribute__((cf_returns_not_retained));
extern unsigned CMFormatDescriptionGetMediaType(CMFormatDescriptionRef);
extern unsigned CMFormatDescriptionGetMediaSubType(CMFormatDescriptionRef);
extern const AudioStreamBasicDescription *
CMAudioFormatDescriptionGetStreamBasicDescription(CMFormatDescriptionRef);
typedef int OSStatus;
typedef __SIZE_TYPE__ size_t;
enum { kCMBlockBufferBadPointerParameterErr = -12705,
       kCMBlockBufferBadLengthParameterErr = -12704,
       kCMBlockBufferNoErr = 0 };
extern size_t CMBlockBufferGetDataLength(CMBlockBufferRef);
extern OSStatus CMBlockBufferAssureBlockMemory(CMBlockBufferRef);
extern OSStatus CMBlockBufferGetDataPointer(CMBlockBufferRef, size_t, size_t *,
                                            size_t *, char **);
extern OSStatus CMBlockBufferCopyDataBytes(CMBlockBufferRef, size_t, size_t, void *);
extern OSStatus CMBlockBufferReplaceDataBytes(const void *, CMBlockBufferRef,
                                              size_t, size_t);
