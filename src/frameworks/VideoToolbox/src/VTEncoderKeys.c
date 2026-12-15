// SPDX-License-Identifier: GPL-3.0-or-later
#ifdef DARLING_STANDALONE_OVERLAY
#include "VTPropertiesABI.h"
#else
#include <VideoToolbox/VideoToolbox.h>
#endif

const CFStringRef kVTVideoEncoderList_EncoderID = CFSTR("EncoderID");
const CFStringRef kVTVideoEncoderSpecification_EncoderID = CFSTR("EncoderID");
const CFStringRef kVTCompressionPropertyKey_OutputBitDepth = CFSTR("OutputBitDepth");
const CFStringRef kVTCompressionPropertyKey_PixelTransferProperties = CFSTR("PixelTransferProperties");
const CFStringRef kVTHDRMetadataInsertionMode_Auto = CFSTR("HDRMetadataInsertionMode_Auto");
const CFStringRef kVTProfileLevel_HEVC_Main42210_AutoLevel = CFSTR("HEVC_Main42210_AutoLevel");
