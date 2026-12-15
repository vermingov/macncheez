// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#ifdef DARLING_STANDALONE_OVERLAY
#import "FoundationABI.h"
typedef signed char BOOL;
#else
#import <Foundation/Foundation.h>
#endif

typedef enum AVAudioApplicationRecordPermission : long {
    AVAudioApplicationRecordPermissionDenied = 'deny',
    AVAudioApplicationRecordPermissionGranted = 'grnt',
    AVAudioApplicationRecordPermissionUndetermined = 'undt'
} AVAudioApplicationRecordPermission;

@interface AVAudioApplication : NSObject
+ (instancetype)sharedInstance;
@property(nonatomic, readonly) AVAudioApplicationRecordPermission recordPermission;
+ (void)requestRecordPermissionWithCompletionHandler:(void (^)(BOOL granted))completion;
@property(nonatomic, readonly, getter=isInputMuted) BOOL inputMuted;
- (BOOL)setInputMuted:(BOOL)muted error:(NSError **)error;
- (BOOL)setInputMuteStateChangeHandler:(BOOL (^)(BOOL))handler error:(NSError **)error;
@end
