// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#ifdef DARLING_STANDALONE_OVERLAY
#include "DescriptionABI.h"
#else
#include <CoreMedia/CMFormatDescription.h>
#endif

typedef CFStringRef CMImageDescriptionFlavor;
typedef CFStringRef CMSoundDescriptionFlavor;
CM_EXPORT const CMImageDescriptionFlavor kCMImageDescriptionFlavor_ISOFamily;
CM_EXPORT const CMSoundDescriptionFlavor kCMSoundDescriptionFlavor_ISOFamily;
enum {
    kCMFormatDescriptionBridgeError_AllocationFailed = -12713,
    kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription = -12714,
    kCMFormatDescriptionBridgeError_InvalidFormatDescription = -12715,
    kCMFormatDescriptionBridgeError_IncompatibleFormatDescription = -12716,
    kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor = -12717
};
CM_EXPORT OSStatus CMVideoFormatDescriptionCreateFromBigEndianImageDescriptionData(
    CFAllocatorRef allocator, const uint8_t *bytes, size_t size, CFStringEncoding encoding,
    CMImageDescriptionFlavor flavor, CMVideoFormatDescriptionRef *result);
CM_EXPORT OSStatus CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionData(
    CFAllocatorRef allocator, const uint8_t *bytes, size_t size,
    CMSoundDescriptionFlavor flavor, CMAudioFormatDescriptionRef *result);
