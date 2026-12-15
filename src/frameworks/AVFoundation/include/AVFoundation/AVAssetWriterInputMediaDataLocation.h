// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
typedef NSString *AVAssetWriterInputMediaDataLocation;
extern NSString *const AVAssetWriterInputMediaDataLocationInterleavedWithMainMediaData;
extern NSString *const AVAssetWriterInputMediaDataLocationSparselyInterleavedWithMainMediaData;

@interface AVAssetWriterInput (MediaDataLocation)
@property(nonatomic, copy) AVAssetWriterInputMediaDataLocation mediaDataLocation;
@end
