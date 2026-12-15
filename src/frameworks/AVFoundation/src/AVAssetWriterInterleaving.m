// SPDX-License-Identifier: GPL-3.0-or-later
#ifdef DARLING_STANDALONE_OVERLAY
#import "WriterABI.h"
#import <AVFoundation/AVAssetWriterInputMediaDataLocation.h>
#import "AVAssetWriterMuxState.h"
#else
#import "AVAssetWriterPrivate.h"
#import <objc/runtime.h>
#endif

// Typed, opaque values compared by string equality at the API boundary.
NSString *const AVAssetWriterInputMediaDataLocationInterleavedWithMainMediaData =
    @"AVAssetWriterInputMediaDataLocationInterleavedWithMainMediaData";
NSString *const AVAssetWriterInputMediaDataLocationSparselyInterleavedWithMainMediaData =
    @"AVAssetWriterInputMediaDataLocationSparselyInterleavedWithMainMediaData";

static char locationKey, progressKey;

@implementation AVAssetWriterInput (MediaDataLocation)
- (NSString *)mediaDataLocation {
    return objc_getAssociatedObject(self, &locationKey) ?:
        AVAssetWriterInputMediaDataLocationInterleavedWithMainMediaData;
}

- (void)setMediaDataLocation:(NSString *)location {
    if (![location isEqualToString:AVAssetWriterInputMediaDataLocationInterleavedWithMainMediaData] &&
        ![location isEqualToString:AVAssetWriterInputMediaDataLocationSparselyInterleavedWithMainMediaData])
        [NSException raise:NSInvalidArgumentException format:@"Unsupported media data location"];
#ifdef DARLING_STANDALONE_OVERLAY
    _AVAssetWriterInputState *state = [self valueForKey:@"internal"];
    AVAssetWriter *writer = state->_writer;
#else
    AVAssetWriter *writer = [self _darlingWriter];
#endif
    if (writer && writer.status != 0)
        [NSException raise:NSInternalInconsistencyException format:@"Writing has already started"];
    objc_setAssociatedObject(self, &locationKey, location, OBJC_ASSOCIATION_COPY);
}
@end

// The regular inputs still drive interleaving. Once each has contributed a
// packet, flush FFmpeg's queue without waiting for a gap in a sparse track.
@interface AVAWInterleaveProgress : NSObject {
@public
    unsigned regular;
    unsigned arrived;
    BOOL hasSparse;
}
@end
@implementation AVAWInterleaveProgress
@end

BOOL AVAWAdvanceTracks(AVAssetWriter *writer, NSArray *inputs, AVAssetWriterInput *input, AVAWMux *mux) {
    AVAWInterleaveProgress *progress = objc_getAssociatedObject(writer, &progressKey);
    if (!progress) {
        progress = [AVAWInterleaveProgress new];
        for (size_t i = 0; i < inputs.count; ++i) {
            AVAssetWriterInput *track = inputs[i];
            int index = [track _stream];
            if (index < 0)
                continue;
            if (index >= (int)(sizeof(unsigned) * 8))
                return NO;
            if ([track.mediaDataLocation isEqualToString:AVAssetWriterInputMediaDataLocationSparselyInterleavedWithMainMediaData])
                progress->hasSparse = YES;
            else
                progress->regular |= 1u << index;
        }
        objc_setAssociatedObject(writer, &progressKey, progress, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
#if !__has_feature(objc_arc)
        [progress release];
#endif
    }
    if (!progress->hasSparse)
        return YES;
    int index = [input _stream];
    if (index < 0 || index >= (int)(sizeof(unsigned) * 8))
        return NO;
    progress->arrived |= 1u << index;
    if ((progress->arrived & progress->regular) != progress->regular)
        return YES;
    progress->arrived = 0;
#ifdef DARLING_STANDALONE_OVERLAY
    return av_interleaved_write_frame(mux->format, 0) >= 0;
#else
    return AVAWMuxDrain(mux);
#endif
}

#ifdef DARLING_STANDALONE_OVERLAY
// The full source build includes this method in AVAssetWriter.m.
#define STATE(instance) ((_AVAssetWriterState *)[(instance) valueForKey:@"internal"])
@implementation AVAssetWriter (PacketWriting)
#include "AVAssetWriterPacket.inc"
@end
#endif
