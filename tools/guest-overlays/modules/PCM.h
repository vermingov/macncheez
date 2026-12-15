// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "Samples.h"
typedef struct AudioBuffer { unsigned mNumberChannels, mDataByteSize; void *mData; } AudioBuffer;
typedef struct AudioBufferList { unsigned mNumberBuffers; AudioBuffer mBuffers[1]; } AudioBufferList;
typedef struct AudioChannelDescription {
    unsigned mChannelLabel, mChannelFlags;
    float mCoordinates[3];
} AudioChannelDescription;
typedef struct AudioChannelLayout {
    unsigned mChannelLayoutTag, mChannelBitmap, mNumberChannelDescriptions;
    AudioChannelDescription mChannelDescriptions[1];
} AudioChannelLayout;
enum { kCMSampleBufferError_InvalidMediaFormat = -12743,
       kCMSampleBufferError_InvalidSampleData = -12742,
       kCMSampleBufferError_SampleIndexOutOfRange = -12734,
       kCMSampleBufferError_ArrayTooSmall = -12737 };
extern OSStatus CMSampleBufferSetDataBufferFromAudioBufferList(CMSampleBufferRef, CFAllocatorRef,
    CFAllocatorRef, unsigned, const AudioBufferList *);
extern OSStatus CMSampleBufferCopyPCMDataIntoAudioBufferList(CMSampleBufferRef, int, int, AudioBufferList *);
extern const AudioChannelLayout *CMAudioFormatDescriptionGetChannelLayout(CMFormatDescriptionRef, size_t *);
extern const void *CMAudioFormatDescriptionGetMagicCookie(CMFormatDescriptionRef, size_t *);
