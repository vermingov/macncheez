// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "FoundationABI.h"
@interface NSObject (Copy)
- (id)copy;
@end
typedef int OSStatus;
typedef unsigned AVAudioFrameCount;
typedef struct AudioTimeStamp AudioTimeStamp;
typedef struct AudioBufferList AudioBufferList;
typedef int (^AVAudioSinkNodeReceiverBlock)(const AudioTimeStamp *, unsigned,
                                            const AudioBufferList *);
@interface AVAudioNode : NSObject
- (unsigned long)numberOfInputs;
- (unsigned long)numberOfOutputs;
@end
@interface AVAudioSinkNode : AVAudioNode
- (instancetype)initWithReceiverBlock:(AVAudioSinkNodeReceiverBlock)receiver;
- (instancetype)initWithRealtimeSafeReceiverBlock:(AVAudioSinkNodeReceiverBlock)receiver;
- (OSStatus)_receiveAt:(const AudioTimeStamp *)stamp
                frames:(AVAudioFrameCount)count
               buffers:(const AudioBufferList *)buffers;
@end
