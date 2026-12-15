// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import <AVFAudio/AVAudioNode.h>
#import <CoreAudio/CoreAudioTypes.h>

NS_ASSUME_NONNULL_BEGIN
typedef OSStatus (^AVAudioSinkNodeReceiverBlock)(const AudioTimeStamp *timestamp,
    AVAudioFrameCount frameCount, const AudioBufferList *inputData);

@interface AVAudioSinkNode : AVAudioNode
- (instancetype)initWithReceiverBlock:(AVAudioSinkNodeReceiverBlock)block;
- (instancetype)initWithRealtimeSafeReceiverBlock:(AVAudioSinkNodeReceiverBlock)block;
@end
NS_ASSUME_NONNULL_END
