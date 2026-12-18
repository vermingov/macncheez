// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#include <dispatch/dispatch.h>

@interface NSWindow : NSObject
- (BOOL)isVisible;
- (BOOL)inLiveResize;
- (void)disableFlushWindow;
- (void)enableFlushWindow;
- (void)flushWindowIfNeeded;
@end

// Keep the compositor's last presented buffer while a live resize is waiting
// for the client. A discarded completion must also balance its flush hold.
@interface MCResizeHold : NSObject
@property(nonatomic, weak) NSWindow *window;
- (void)finish;
@end

@implementation MCResizeHold
- (void)finish {
    NSWindow *window;
    @synchronized (self) {
        window = self.window;
        self.window = nil;
    }
    if (!window) return;
    void (^releaseHold)(void) = ^{
        [window enableFlushWindow];
        [window flushWindowIfNeeded];
    };
    if ([NSThread isMainThread]) releaseHold();
    else dispatch_async(dispatch_get_main_queue(), releaseHold);
}
- (void)dealloc {
    [self finish];
}
@end

@implementation NSWindow (WindowSnapshot)
// QUIRK: WebKit accepts a nil readiness handler or invokes a void block
// when its view is ready. Direct open-source caller evidence, version range
// unknown. See check-snapshot.m for overlapping holds and invalidation.
// https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/UIProcess/API/mac/WKWebViewMac.mm#L153
// https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/UIProcess/API/Cocoa/WKWebView.mm#L2088
- (void (^)(void))_holdResizeSnapshotWithReason:(NSString *)reason {
    if (![NSThread isMainThread] || ![self isVisible] || ![self inLiveResize]) return nil;
    MCResizeHold *hold = [MCResizeHold new];
    hold.window = self;
    [self disableFlushWindow];
    return ^{ [hold finish]; };
}
@end
