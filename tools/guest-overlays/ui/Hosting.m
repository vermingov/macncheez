// SPDX-License-Identifier: GPL-3.0-or-later
#import "Hosting.h"

static _Bool validFrame(CGRect frame) {
    return __builtin_isfinite(frame.origin.x) && __builtin_isfinite(frame.origin.y) &&
           __builtin_isfinite(frame.size.width) && __builtin_isfinite(frame.size.height) &&
           frame.size.width >= 0 && frame.size.height >= 0;
}

// Restore the AppKit container state using the same keys as Cocotron's
// NSView. The caller supplies the live root, so don't unarchive subviews.
_Bool configureArchive(NSView *view, NSCoder *coder) {
    if (![coder allowsKeyedCoding]) return 0;
    @try {
        CGRect frame = {0};
        if ([coder containsValueForKey:@"NSFrame"])
            frame = [coder decodeRectForKey:@"NSFrame"];
        else if ([coder containsValueForKey:@"NSFrameSize"])
            frame.size = [coder decodeSizeForKey:@"NSFrameSize"];
        else
            return 0;
        if (!validFrame(frame)) return 0;
        view.frame = frame;
        if ([coder containsValueForKey:@"NSBounds"]) {
            CGRect bounds = [coder decodeRectForKey:@"NSBounds"];
            if (!validFrame(bounds)) return 0;
            [view setBounds:bounds];
        }
        if ([coder containsValueForKey:@"NSvFlags"]) {
            unsigned int flags = [coder decodeIntForKey:@"NSvFlags"];
            [view setAutoresizingMask:flags & 0x3f];
            [view setHidden:(flags >> 31)];
        }
        return ![coder error];
    } @catch (id error) {
        return 0;
    }
}
