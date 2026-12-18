// SPDX-License-Identifier: GPL-3.0-or-later
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <pthread.h>

@implementation NSApplication (EventDispatch)
// QUIRK: restore the current event before re-sending a key event. WebKit
// calls this setter before sendEvent:. Use Cocotron's own event storage
// and lock so currentEvent has the same lifetime as a dequeued event.
// Version range unknown. Test: check-detach.m.
// https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/UIProcess/mac/WebViewImpl.mm#L5222
// https://github.com/darlinghq/darling-cocotron/blob/0ba89797a91326dba98c83fbfac9ae036e71df6f/AppKit/NSApplication.m#L2301
- (void)_setCurrentEvent:(NSEvent *)event {
    pthread_mutex_lock(_lock);
    _currentEvent = event;
    pthread_mutex_unlock(_lock);
}
@end

@implementation NSMenu (ContextClick)
// QUIRK: WebKit classifies a mouse event before forwarding it to a page.
// Its public SPI header defines None (0) and ContextMenu (1). The event
// mapping is an approved inference from AppKit's secondary click behavior.
// Version range unknown. Test: check-detach.m.
// https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebCore/PAL/pal/spi/mac/NSMenuSPI.h#L42
// https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/Shared/mac/WebEventFactory.mm#L84
+ (NSInteger)menuTypeForEvent:(NSEvent *)event {
    NSEventType type = event.type;
    return type == NSRightMouseDown ||
        (type == NSLeftMouseDown && (event.modifierFlags & NSEventModifierFlagControl));
}
@end

// Cocotron records enter/leave on each tracking area. A cursor rectangle
// owns the cursor it installs during cursorUpdate:, unlike ordinary areas.
// https://github.com/darlinghq/darling-cocotron/blob/0ba89797a91326dba98c83fbfac9ae036e71df6f/AppKit/NSView.m#L2699
// https://github.com/darlinghq/darling-cocotron/blob/0ba89797a91326dba98c83fbfac9ae036e71df6f/AppKit/NSWindow.m#L5716
@interface NSCursorRect : NSObject
- (NSCursor *)cursor;
@end
@interface NSTrackingArea (CursorState)
- (BOOL)_mouseInside;
@end

@implementation NSWindow (ActiveRectCursor)
- (NSCursor *)mc_activeRectCursor {
    for (NSTrackingArea *area in [_trackingAreas reverseObjectEnumerator]) {
        if (!(area.options & NSTrackingCursorUpdate) || !area._mouseInside) continue;
        NSCursorRect *owner = area.owner;
        if ([owner isKindOfClass:[NSCursorRect class]]) return owner.cursor;
    }
    return nil;
}
@end

@implementation NSApplication (ActiveRectCursor)
// QUIRK: both WebKit clients yield to an active AppKit cursor rectangle.
// Consult only the existing key window's tracking state. Version range
// unknown. Test: check-detach.m and the focused pointer test.
// https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKit/UIProcess/mac/PageClientImplMac.mm#L336
// https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebKitLegacy/mac/WebCoreSupport/WebChromeClient.mm#L817
- (NSCursor *)_cursorRectCursor {
    return [self.keyWindow mc_activeRectCursor];
}
@end

// The pinned Cocotron window helper records the direction around
// makeFirstResponder: and restores it afterwards (AppKit/NSWindow.m).
@interface NSWindow (CocotronSelection)
- (void)_makeFirstResponder:(NSResponder *)responder selecting:(NSSelectionDirection)direction;
@end

// An absent neighbour leaves the current responder alone. In particular,
// sending makeFirstResponder:nil here would resign an embedded editor.
// https://developer.apple.com/documentation/appkit/nswindow/selectkeyview(following:)
// https://developer.apple.com/documentation/appkit/nswindow/selectkeyview(preceding:)
@implementation NSWindow (KeyViewSelection)
+ (void)load {
    method_exchangeImplementations(class_getInstanceMethod(self, @selector(selectKeyViewFollowingView:)),
                                   class_getInstanceMethod(self, @selector(mc_followingView:)));
    method_exchangeImplementations(class_getInstanceMethod(self, @selector(selectKeyViewPrecedingView:)),
                                   class_getInstanceMethod(self, @selector(mc_precedingView:)));
}
- (void)mc_followingView:(NSView *)view {
    NSView *candidate = [view nextValidKeyView];
    if (candidate) [self _makeFirstResponder:candidate selecting:NSSelectingNext];
}
- (void)mc_precedingView:(NSView *)view {
    NSView *candidate = [view previousValidKeyView];
    if (candidate) [self _makeFirstResponder:candidate selecting:NSSelectingPrevious];
}
@end
