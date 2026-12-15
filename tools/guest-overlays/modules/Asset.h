// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../FoundationABI.h"
#import "Media.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
#pragma clang assume_nonnull begin
@class NSURL;
@protocol AVAsynchronousKeyValueLoading
@end
@interface AVAsset : NSObject <AVAsynchronousKeyValueLoading>
- (CMTime)duration;
@end
@interface AVURLAsset : AVAsset
- (instancetype)initWithURL:(NSURL *)url options:(id _Nullable)options;
- (NSURL *)URL;
@end
typedef NSString *AVFileType __attribute__((swift_wrapper(struct)));
extern AVFileType const AVFileTypeMPEG4;
extern NSString *const AVAssetExportPresetPassthrough;
@interface AVAssetExportSession : NSObject
@end
@interface AVAssetExportSession (Passthrough)
- (instancetype _Nullable)initWithAsset:(AVAsset *)asset presetName:(NSString *)preset;
@end
@interface DarlingExportTask : NSObject
- (void)cancel;
- (void)start:(AVAssetExportSession *)session url:(NSURL *)url type:(AVFileType)type
   completion:(void (^)(int result))callback;
@end
void loadAssetDuration(AVAsset *, void (^)(CMTime, _Bool));
AVFileType guestMPEG4(void);
#pragma clang assume_nonnull end
