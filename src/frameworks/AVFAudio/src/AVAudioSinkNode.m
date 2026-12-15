// SPDX-License-Identifier: GPL-3.0-or-later
#ifdef DARLING_STANDALONE_OVERLAY
#import "Sink.h"
#else
#import <AVFAudio/AVAudioSinkNode.h>
#endif

@implementation AVAudioSinkNode {
  AVAudioSinkNodeReceiverBlock _receiver;
}

- (instancetype)initWithReceiverBlock:(AVAudioSinkNodeReceiverBlock)receiver {
  self = [super init];
  if (self && !receiver) {
#if !__has_feature(objc_arc)
    [self release];
#endif
    return (id)0;
  }
  if (self)
    _receiver = [receiver copy];
  return self;
}

#if !__has_feature(objc_arc)
- (void)dealloc {
  [_receiver release];
  [super dealloc];
}
#endif

- (instancetype)initWithRealtimeSafeReceiverBlock:(AVAudioSinkNodeReceiverBlock)receiver {
  return [self initWithReceiverBlock:receiver];
}
- (unsigned long)numberOfInputs {
  return 1;
}
- (unsigned long)numberOfOutputs {
  return 0;
}

// Engine-side delivery. The receiver borrows the buffers until it returns.
- (OSStatus)_receiveAt:(const AudioTimeStamp *)stamp
                frames:(AVAudioFrameCount)count
               buffers:(const AudioBufferList *)buffers {
  if (!_receiver || !buffers || !stamp)
    return -50;
  return _receiver(stamp, count, buffers);
}
@end
