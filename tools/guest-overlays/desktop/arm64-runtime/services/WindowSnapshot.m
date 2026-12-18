// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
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

@protocol MCSeparatorAdapter
- (NSRect)scrollViewFrame;
@end

static char separatorAdaptersKey;
static char inspectorBarKey;

@implementation NSWindow (WindowAttachments)
// QUIRK: registration probes the frame each time and keeps a set. WebKit
// unregisters while the view is moving off its old window. Keep this set
// until object disposal, past BaseAppKit's release of the original set.
// Evidence: Cocotron's macOS 26.7.3 observations and the open WebKit caller.
// https://github.com/darlinghq/darling-cocotron/blob/0ba89797a91326dba98c83fbfac9ae036e71df6f/tests/appkit-scroll-view-separator-tracking.m
// https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/UIProcess/mac/WebViewImpl.mm#L2307
// Test: check-detach.m
- (BOOL)registerScrollViewSeparatorTrackingAdapter:(id<MCSeparatorAdapter>)adapter {
    [adapter scrollViewFrame];
    NSMutableSet *adapters = objc_getAssociatedObject(self, &separatorAdaptersKey);
    if (!adapters) {
        adapters = [NSMutableSet new];
        objc_setAssociatedObject(self, &separatorAdaptersKey, adapters, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [adapters addObject:adapter];
    return YES;
}
- (void)unregisterScrollViewSeparatorTrackingAdapter:(id)adapter {
    NSMutableSet *adapters = objc_getAssociatedObject(self, &separatorAdaptersKey);
    if (adapter) [adapters removeObject:adapter];
}

// QUIRK: WebKit queries the current window's optional inspector bar when
// the web view is first responder. The public WebKit test header declares
// the matching setter. Version range unknown. Test: check-detach.m.
// https://github.com/WebKit/WebKit/blob/b121d4faa6d8fcfe4e477df3c6ec40d792934175/Tools/TestWebKitAPI/Helpers/mac/AppKitSPI.h
// https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/UIProcess/mac/WebViewImpl.mm#L2930
- (id)inspectorBar {
    return objc_getAssociatedObject(self, &inspectorBarKey);
}
- (void)setInspectorBar:(id)bar {
    objc_setAssociatedObject(self, &inspectorBarKey, bar, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
@end

@interface NSTextInputContext : NSObject
@end

// The guest backend has a single keyboard layout. Keep the optional locale
// selection on each context as WebKit enters and leaves editable fields.
// https://developer.apple.com/documentation/appkit/nstextinputcontext/allowedinputsourcelocales
static char inputLocalesKey;
@implementation NSTextInputContext (InputSourceLocales)
- (NSArray<NSString *> *)allowedInputSourceLocales {
    return objc_getAssociatedObject(self, &inputLocalesKey);
}
- (void)setAllowedInputSourceLocales:(NSArray<NSString *> *)locales {
    objc_setAssociatedObject(self, &inputLocalesKey, locales, OBJC_ASSOCIATION_COPY_NONATOMIC);
}
@end
