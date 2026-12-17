// SPDX-License-Identifier: GPL-3.0-or-later
#ifdef DARLING_STANDALONE_OVERLAY
#import "WriterABI.h"
#import <AVFoundation/AVMetadataItemCommon.h>
#import <AVFoundation/AVMutableMetadataItemCommon.h>
#import "AVAssetWriterMuxState.h"
#import "FormatOffset.h"

typedef struct AVDictionary AVDictionary;
extern int av_dict_set(AVDictionary **, const char *, const char *, int);
static bool AVAWMuxSetTag(AVAWMux *mux, const char *key, const char *value) {
    AVDictionary **tags = (AVDictionary **)((char *)mux->format + AVAW_METADATA_OFFSET);
    return !mux->started && av_dict_set(tags, key, value, 0) >= 0;
}
#else
#import "AVAssetWriterPrivate.h"
#import <AVFoundation/AVMutableMetadataItem.h>
#import <AVFoundation/AVVideoSettings.h>
#import <objc/runtime.h>
#endif

// The two common identifiers are opaque. Use Darling's key space and keys.
NSString *const AVMetadataCommonIdentifierTitle = @"comn/title";
NSString *const AVMetadataCommonIdentifierDescription = @"comn/description";
#ifdef DARLING_STANDALONE_OVERLAY
NSString *const AVVideoExpectedSourceFrameRateKey = @"ExpectedFrameRate";
#endif
static char keySlot, spaceSlot, identifierSlot, valueSlot;

@implementation AVMetadataItem (Common)
#include "AVMetadataGetters.inc"
@end

@implementation AVMutableMetadataItem (Common)
#ifdef DARLING_STANDALONE_OVERLAY
// The base nightly made this a direct NSObject subclass.
#include "AVMetadataGetters.inc"
#else
@dynamic identifier, keySpace, key, value;
#endif

- (void)setKey:(id)key {
    objc_setAssociatedObject(self, &identifierSlot, nil, OBJC_ASSOCIATION_COPY);
    objc_setAssociatedObject(self, &keySlot, key, OBJC_ASSOCIATION_COPY);
}
- (void)setKeySpace:(NSString *)space {
    objc_setAssociatedObject(self, &identifierSlot, nil, OBJC_ASSOCIATION_COPY);
    objc_setAssociatedObject(self, &spaceSlot, space, OBJC_ASSOCIATION_COPY);
}
- (void)setIdentifier:(NSString *)identifier {
    NSString *key = nil;
    if ([identifier isEqualToString:AVMetadataCommonIdentifierTitle])
        key = AVMetadataCommonKeyTitle;
    else if ([identifier isEqualToString:AVMetadataCommonIdentifierDescription])
        key = AVMetadataCommonKeyDescription;
    self.key = key;
    self.keySpace = key ? AVMetadataKeySpaceCommon : nil;
    objc_setAssociatedObject(self, &identifierSlot, identifier, OBJC_ASSOCIATION_COPY);
}
- (void)setValue:(id)value {
    objc_setAssociatedObject(self, &valueSlot, value, OBJC_ASSOCIATION_COPY);
}
@end

BOOL AVAWWriteMetadata(AVAWMux *mux, NSArray *items) {
    for (size_t i = 0; i < items.count; ++i) {
        AVMetadataItem *item = items[i];
        NSString *key = item.commonKey;
        if (![key isEqualToString:AVMetadataCommonKeyTitle] &&
            ![key isEqualToString:AVMetadataCommonKeyDescription])
            continue;
        NSString *text = item.stringValue;
        if (text && !AVAWMuxSetTag(mux, key.UTF8String, text.UTF8String))
            return NO;
    }
    return YES;
}
