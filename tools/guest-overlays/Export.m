// SPDX-License-Identifier: GPL-3.0-or-later
#import "modules/Asset.h"
#import "ui/Shaders.h"

@interface NSObject (AssetTypes)
+ (Class)class;
- (signed char)isKindOfClass:(Class)type;
@end
@interface NSURL (LocalFile)
- (signed char)isFileURL;
- (NSString *)path;
@end
@interface NSString (AssetText)
- (signed char)isEqualToString:(NSString *)other;
- (const char *)fileSystemRepresentation;
@end
@interface NSArray : NSObject
+ (instancetype)arrayWithObject:(id)object;
- (unsigned long)count;
@end
@interface AVAsset (Properties)
- (NSArray *)tracks;
- (long)statusOfValueForKey:(NSString *)key error:(NSError **)error;
- (void)loadValuesAsynchronouslyForKeys:(NSArray *)keys completionHandler:(void (^)(void))callback;
@end
extern void objc_setAssociatedObject(id, const void *, id, unsigned long);
extern id objc_getAssociatedObject(id, const void *);
extern void *dispatch_get_global_queue(long, unsigned long);
extern void dispatch_async(void *, void (^)(void));
extern int AVExportPassthroughMP4(const char *, const char *, _Bool (*)(void *), void *);
static char assetKey;

@implementation AVAssetExportSession (Passthrough)
- (instancetype)initWithAsset:(AVAsset *)asset presetName:(NSString *)preset {
    if (![preset isEqualToString:AVAssetExportPresetPassthrough] ||
        ![asset isKindOfClass:[AVURLAsset class]]) return 0;
    if ((self = [self init])) objc_setAssociatedObject(self, &assetKey, asset, 1);
    return self;
}
+ (instancetype)exportSessionWithAsset:(AVAsset *)asset presetName:(NSString *)preset {
    return [[self alloc] initWithAsset:asset presetName:preset];
}
- (AVAsset *)asset { return objc_getAssociatedObject(self, &assetKey); }
- (NSArray *)supportedFileTypes { return [NSArray arrayWithObject:AVFileTypeMPEG4]; }
@end

@implementation DarlingExportTask {
    _Atomic(_Bool) _cancelled;
}
- (void)cancel { _cancelled = 1; }
- (_Bool)cancelled { return _cancelled; }
static _Bool cancelled(void *task) {
    return [(__bridge DarlingExportTask *)task cancelled];
}
- (void)start:(AVAssetExportSession *)session url:(NSURL *)url type:(AVFileType)type
   completion:(void (^)(int))callback {
    AVURLAsset *asset = (AVURLAsset *)[session asset];
    NSURL *input = [asset URL];
    if (![input isFileURL] || ![url isFileURL] || ![type isEqualToString:AVFileTypeMPEG4]) {
        callback(-2);
        return;
    }
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        @autoreleasepool {
            int result = AVExportPassthroughMP4([[input path] fileSystemRepresentation],
                                                [[url path] fileSystemRepresentation],
                                                cancelled, (__bridge void *)self);
            callback(result && [self cancelled] ? -3 : result);
        }
    });
}
@end

void loadAssetDuration(AVAsset *asset, void (^callback)(CMTime, _Bool)) {
    [asset loadValuesAsynchronouslyForKeys:[NSArray arrayWithObject:@"duration"] completionHandler:^{
        NSError *error = 0;
        _Bool valid = [asset statusOfValueForKey:@"duration" error:&error] == 2 &&
                      (![asset isKindOfClass:[AVURLAsset class]] || [[asset tracks] count] > 0);
        callback([asset duration], valid);
    }];
}
AVFileType guestMPEG4(void) { return AVFileTypeMPEG4; }
