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
static CGImageRef bitmap(NSImage *image) {
    NSArray *reps = image.representations;
    if (reps.count != 1 || ![reps.firstObject isKindOfClass:[NSBitmapImageRep class]]) return NULL;
    return [(NSBitmapImageRep *)reps.firstObject CGImage];
}

// WebKit provides immutable, packed bitmap snapshots. Only compare the
// same format and geometry. Failure to obtain the bytes means repaint.
// https://developer.apple.com/documentation/coregraphics/cgdataprovider/data
static BOOL sameFrame(NSImage *last, NSImage *current) {
    if (!last || !NSEqualSizes(last.size, current.size)) return NO;
    CGImageRef a = bitmap(last), b = bitmap(current);
    if (!a || !b || CGImageGetWidth(a) != CGImageGetWidth(b) ||
        CGImageGetHeight(a) != CGImageGetHeight(b) ||
        CGImageGetBitmapInfo(a) != CGImageGetBitmapInfo(b) ||
        CGImageGetBitsPerPixel(a) != 32 || CGImageGetBitsPerPixel(b) != 32 ||
        CGImageGetBytesPerRow(a) != CGImageGetBytesPerRow(b) ||
        CGImageGetColorSpace(a) != CGImageGetColorSpace(b)) return NO;
    // Avoid allocating two extra copies of a large display.
    size_t height = CGImageGetHeight(a);
    if (!height || CGImageGetBytesPerRow(a) > (16 * 1024 * 1024) / height) return NO;
    NSData *left = (__bridge_transfer NSData *)CGDataProviderCopyData(CGImageGetDataProvider(a));
    NSData *right = (__bridge_transfer NSData *)CGDataProviderCopyData(CGImageGetDataProvider(b));
    return left.length && [left isEqualToData:right];
}

@interface MCSoftwarePage : NSView
@property(nonatomic, weak) WKWebView *target;
@property(nonatomic, strong) id monitor;
@property(nonatomic) NSUInteger generation;
@property(nonatomic) unsigned repeats;
@property(nonatomic) BOOL idle;
@property(nonatomic) BOOL input;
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
    if (self.isOpaque && !self.isFlipped && NSEqualSizes(self.pageImage.size, self.bounds.size)) {
        CGImageRef image = bitmap(self.pageImage);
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

// Only observe that an event reached this guest window. Return every
// event untouched. An in-flight render always finishes before the next one.
- (void)watchActivity {
    __weak MCSoftwarePage *weakSelf = self;
    NSEventMask mask = NSEventMaskKeyDown | NSEventMaskKeyUp | NSEventMaskScrollWheel |
        NSEventMaskLeftMouseDown | NSEventMaskLeftMouseUp | NSEventMaskRightMouseDown |
        NSEventMaskRightMouseUp | NSEventMaskMouseMoved | NSEventMaskLeftMouseDragged;
    self.monitor = [NSEvent addLocalMonitorForEventsMatchingMask:mask handler:^NSEvent *(NSEvent *event) {
        MCSoftwarePage *page = weakSelf;
        if (page.window && event.window == page.window) {
            page.input = YES;
            page.repeats = 0;
            if (page.idle) {
                page.idle = NO;
                [page scheduleAfterMilliseconds:8];
            }
        }
        return event;
    }];
}
- (void)dealloc {
    if (_monitor) [NSEvent removeMonitor:_monitor];
}

// A single in-flight snapshot bounds both memory and the work queued on
// WebKit's main thread. A detached view cannot be retained by the timer.
- (void)scheduleAfterMilliseconds:(int)delay {
    __weak MCSoftwarePage *weakSelf = self;
    NSUInteger generation = ++self.generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        MCSoftwarePage *page = weakSelf;
        if (page && generation == page.generation) [page presentPage];
    });
}
- (void)presentPage {
    WKWebView *view = self.target;
    NSWindow *window = view.window;
    if (!window || window != self.window) return;
    self.idle = NO;
    BOOL interacted = self.input;
    self.input = NO;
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
    NSTimeInterval start = [NSProcessInfo processInfo].systemUptime;
    dispatch_time_t next = dispatch_time(DISPATCH_TIME_NOW, 33 * NSEC_PER_MSEC);
    [view takeSnapshotWithConfiguration:nil completionHandler:^(NSImage *image, NSError *error) {
        MCSoftwarePage *page = weakSelf;
        if (!page.target) return;
        if (image) {
            // Cheap or interactive frames never pay for a pixel comparison.
            BOOL slow = [NSProcessInfo processInfo].systemUptime - start > 0.12;
            if (slow && !interacted && !page.input && sameFrame(page.pageImage, image)) {
                if (++page.repeats >= 2 && page.monitor) {
                    page.idle = YES;
                    [page scheduleAfterMilliseconds:750];
                    return;
                }
            } else {
                page.repeats = 0;
                page.pageImage = image;
                [page setNeedsDisplay:YES];
            }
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
    [page watchActivity];
    [host addSubview:page];
    objc_setAssociatedObject(self, &pageKey, page, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [page scheduleAfterMilliseconds:40];
}
@end
