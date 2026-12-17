// SPDX-License-Identifier: GPL-3.0-or-later
// Share method bodies with the CMake build. Use the nightly's exported
// non-fragile ivar offsets and its existing ownership conventions.
#import "WriterABI.h"
NSString *const AVFileTypeAppleM4V = @"com.apple.m4v-video";
extern BOOL AVAWWriteMetadata(AVAWMux *, NSArray *);
#define STATE(instance) ((_AVAssetWriterState *)[(instance) valueForKey:@"internal"])
@implementation AVAssetWriter (FileCreation)
#include "AVAssetWriterStart.inc"
@end
#undef STATE
#define STATE(instance) ((_AVAssetWriterInputState *)[(instance) valueForKey:@"internal"])
@implementation AVAssetWriterInput (VideoFrame)
#include "AVAssetWriterAppend.inc"
@end
