// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#include <stdio.h>
@interface NSWindow : NSObject
- (void (^)(void))_holdResizeSnapshotWithReason:(NSString *)reason;
@end
@interface TestWindow : NSWindow
@end
static int depth, flushed;
static BOOL resizing;
@implementation TestWindow
- (BOOL)isVisible { return YES; }
- (BOOL)inLiveResize { return resizing; }
- (void)disableFlushWindow { ++depth; }
- (void)enableFlushWindow { --depth; }
- (void)flushWindowIfNeeded { if (depth == 0) ++flushed; }
@end
int main(void) {
    @autoreleasepool {
        // QUIRK: WebKit's optional resize readiness callback.
        TestWindow *window = [TestWindow alloc];
        if ([window _holdResizeSnapshotWithReason:@"idle"]) return 1;
        resizing = YES;
        void (^one)(void) = [window _holdResizeSnapshotWithReason:@"one"];
        void (^two)(void) = [window _holdResizeSnapshotWithReason:@"two"];
        if (!one || !two || depth != 2) return 2;
        two();
        two();
        if (depth != 1 || flushed) return 3;
        one();
        if (depth || flushed != 1) return 4;
        @autoreleasepool {
            (void)[window _holdResizeSnapshotWithReason:@"cancelled"];
        }
        if (depth || flushed != 2) return 5;
        fprintf(stderr, "PASS optional, nested and cancelled window snapshot holds\n");
    }
    return 0;
}
