// SPDX-License-Identifier: GPL-3.0-or-later
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import <CoreGraphics/CoreGraphics.h>
#include <dispatch/dispatch.h>
#include <stdlib.h>
#include <string.h>

@class WKSnapshotConfiguration;
@interface WKWebView : NSView
- (void)takeSnapshotWithConfiguration:(WKSnapshotConfiguration *)config
                    completionHandler:(void (^)(NSImage *, NSError *))reply;
@end

// The translated Wayland backend currently cannot present remote WebKit
// layers. Draw WebKit's own software output in the enclosing AppKit frame,
// outside that layer tree. Mouse events continue to hit the real web view.
// https://developer.apple.com/documentation/webkit/wkwebview/takesnapshot(with:completionhandler:)
@interface MCSoftwarePage : NSView
@property(nonatomic, weak) WKWebView *target;
@property(nonatomic, strong) NSImage *pageImage;
- (void)scheduleAfterMilliseconds:(int)delay;
@end

@implementation MCSoftwarePage
- (NSView *)hitTest:(NSPoint)point { return nil; }
// Only skip the underlying AppKit drawing when the current snapshot
// covers this entire view and the web view itself promises opacity.
- (BOOL)isOpaque {
    WKWebView *view = self.target;
    return self.pageImage && view.window && view.window == self.window &&
        !view.isHiddenOrHasHiddenAncestor && view.isOpaque &&
        NSContainsRect([view convertRect:view.visibleRect toView:self], self.bounds);
}
- (void)drawRect:(NSRect)rect {
    WKWebView *view = self.target;
    if (!view || view.window != self.window || view.isHiddenOrHasHiddenAncestor) return;
    NSRectClip([view convertRect:view.visibleRect toView:self]);
    // WebKit's AppKit snapshot contains a single NSBitmapImageRep.
    // Copy an opaque, unscaled bitmap directly. Keep normal compositing
    // for translucent pages and the image fallback for other layouts.
    NSImageRep *rep = self.pageImage.representations.firstObject;
    if (self.isOpaque && !self.isFlipped && [rep isKindOfClass:[NSBitmapImageRep class]]
        && self.pageImage.representations.count == 1 && NSEqualSizes(self.pageImage.size, self.bounds.size)) {
        CGImageRef image = [(NSBitmapImageRep *)rep CGImage];
        CGContextRef context = (CGContextRef)[[NSGraphicsContext currentContext] graphicsPort];
        if (image && context) {
            CGContextSaveGState(context);
            CGContextSetBlendMode(context, kCGBlendModeCopy);
            CGContextDrawImage(context, self.bounds, image);
            CGContextRestoreGState(context);
            return;
        }
    }
    [self.pageImage drawInRect:self.bounds fromRect:NSZeroRect operation:NSCompositeSourceOver
                      fraction:1 respectFlipped:YES hints:nil];
}

// A single in-flight snapshot bounds both memory and the work queued on
// WebKit's main thread. A detached view cannot be retained by the timer.
- (void)scheduleAfterMilliseconds:(int)delay {
    __weak MCSoftwarePage *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay * NSEC_PER_MSEC),
                   dispatch_get_main_queue(), ^{ [weakSelf presentPage]; });
}
- (void)presentPage {
    WKWebView *view = self.target;
    NSWindow *window = view.window;
    if (!window || window != self.window) return;
    if (!window.isVisible || window.alphaValue <= 0 || view.isHiddenOrHasHiddenAncestor ||
        NSIsEmptyRect(view.bounds)) {
        if (!self.isHidden) self.hidden = YES;
        [self scheduleAfterMilliseconds:180];
        return;
    }
    NSRect destination = [view convertRect:view.bounds toView:self.superview];
    if (!NSEqualRects(destination, self.frame)) self.frame = destination;
    if (self.isHidden) self.hidden = NO;
    __weak MCSoftwarePage *weakSelf = self;
    // Charge snapshot time against the interval. Always yield to the
    // main queue between frames, even if a page exceeded its budget.
    dispatch_time_t next = dispatch_time(DISPATCH_TIME_NOW, 33 * NSEC_PER_MSEC);
    [view takeSnapshotWithConfiguration:nil completionHandler:^(NSImage *image, NSError *error) {
        MCSoftwarePage *page = weakSelf;
        if (!page.target) return;
        if (image) {
            page.pageImage = image;
            [page setNeedsDisplay:YES];
            dispatch_after(next, dispatch_get_main_queue(), ^{ [weakSelf presentPage]; });
        } else {
            [page scheduleAfterMilliseconds:250];
        }
    }];
}
@end

BOOL MCUsesSoftwarePresentation(void) {
    const char *mode = getenv("MACNCHEEZ_WEBKIT_SOFTWARE_PRESENTATION");
    const char *backend = getenv("DARLING_APPKIT_BACKEND");
    return mode ? !strcmp(mode, "1") : (backend && !strcmp(backend, "wayland"));
}

static const char pageKey;
@implementation WKWebView (SoftwarePresentation)
+ (void)load {
    if (!MCUsesSoftwarePresentation()) return;
    method_exchangeImplementations(class_getInstanceMethod(self, @selector(viewDidMoveToWindow)),
                                   class_getInstanceMethod(self, @selector(mc_pageMovedToWindow)));
}
- (void)mc_pageMovedToWindow {
    [self mc_pageMovedToWindow];
    MCSoftwarePage *page = objc_getAssociatedObject(self, &pageKey);
    if (page) {
        page.target = nil;
        [page removeFromSuperview];
        objc_setAssociatedObject(self, &pageKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!self.window) return;
    NSView *host = self.window.contentView.superview ?: self.superview;
    if (!host) return;
    page = [[MCSoftwarePage alloc] initWithFrame:[self convertRect:self.bounds toView:host]];
    page.target = self;
    [host addSubview:page];
    objc_setAssociatedObject(self, &pageKey, page, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [page scheduleAfterMilliseconds:40];
}
@end
