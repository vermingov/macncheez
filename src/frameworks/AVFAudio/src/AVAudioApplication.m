// SPDX-License-Identifier: GPL-3.0-or-later
#import <AVFAudio/AVAudioApplication.h>
#ifdef DARLING_STANDALONE_OVERLAY
#import "PermissionABI.h"
#else
#import <CoreFoundation/CoreFoundation.h>
#import <dispatch/dispatch.h>
#endif

// The process-local decision is advisory to the audio client. A detected
// input device is never evidence of the user's consent.
static BOOL askForMicrophone(void) {
  NSString *purpose = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSMicrophoneUsageDescription"];
  if (![purpose isKindOfClass:[NSString class]] || !purpose.length)
    return 0;
  CFOptionFlags answer = kCFUserNotificationCancelResponse;
  int result = CFUserNotificationDisplayAlert(
      0, kCFUserNotificationCautionAlertLevel, 0, 0, 0,
      (__bridge CFStringRef)@"Allow this application to use your microphone?",
      (__bridge CFStringRef)purpose, (__bridge CFStringRef)@"Deny",
      (__bridge CFStringRef)@"Allow for this run", 0, &answer);
  return result == 0 && answer == kCFUserNotificationAlternateResponse;
}

@implementation AVAudioApplication {
  AVAudioApplicationRecordPermission _permission;
  BOOL (^_inputHandler)(BOOL);
  BOOL _muted;
}

+ (instancetype)sharedInstance {
  static AVAudioApplication *shared;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ shared = [AVAudioApplication new]; });
  return shared;
}

- (instancetype)init {
  self = [super init];
  if (self)
    _permission = AVAudioApplicationRecordPermissionUndetermined;
  return self;
}

- (AVAudioApplicationRecordPermission)recordPermission {
  @synchronized(self) {
    return _permission;
  }
}

+ (void)requestRecordPermissionWithCompletionHandler:(void (^)(BOOL))completion {
  static dispatch_queue_t requests;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    requests = dispatch_queue_create("org.darlinghq.audio.record-permission", 0);
  });
  dispatch_async(requests, ^{
    AVAudioApplication *app = [self sharedInstance];
    if (app.recordPermission == AVAudioApplicationRecordPermissionUndetermined) {
      BOOL granted = askForMicrophone();
      @synchronized(app) {
        app->_permission = granted ? AVAudioApplicationRecordPermissionGranted
                                   : AVAudioApplicationRecordPermissionDenied;
      }
    }
    if (completion)
      completion(app.recordPermission == AVAudioApplicationRecordPermissionGranted);
  });
}

- (BOOL)isInputMuted {
  @synchronized(self) {
    return _muted;
  }
}

- (BOOL)setInputMuteStateChangeHandler:(BOOL (^)(BOOL))handler error:(NSError **)error {
  @synchronized(self) {
#if !__has_feature(objc_arc)
    [_inputHandler release];
#endif
    _inputHandler = [handler copy];
  }
  return 1;
}

- (BOOL)setInputMuted:(BOOL)muted error:(NSError **)error {
  BOOL (^handler)(BOOL);
  @synchronized(self) {
    if (_muted == muted)
      return 1;
    handler = [_inputHandler copy];
  }
  // The macOS application is responsible for muting its own samples.
  BOOL applied = handler && handler(muted);
#if !__has_feature(objc_arc)
  [handler release];
#endif
  if (applied) {
    @synchronized(self) {
      _muted = muted;
    }
  } else if (error) {
    *error = [NSError errorWithDomain:@"NSCocoaErrorDomain" code:3328 userInfo:0];
  }
  return applied;
}

#if !__has_feature(objc_arc)
- (void)dealloc {
  [_inputHandler release];
  [super dealloc];
}
#endif
@end
