// SPDX-License-Identifier: GPL-3.0-or-later
// Runs only inside the private display used by check-guest detach.
#import <Foundation/Foundation.h>
#include <stdio.h>
@interface NSTextInputContext : NSObject
- (instancetype)initWithClient:(id)client;
@property(nonatomic, copy) NSArray<NSString *> *allowedInputSourceLocales;
@end
@interface NSEvent : NSObject
+ (instancetype)mouseEventWithType:(NSUInteger)type location:(NSPoint)location
                      modifierFlags:(NSUInteger)flags timestamp:(NSTimeInterval)time
                       windowNumber:(NSInteger)window context:(id)context
                        eventNumber:(NSInteger)number clickCount:(NSInteger)count pressure:(float)pressure;
@end
static NSEvent *mouseEvent(NSUInteger type, NSUInteger flags) {
    return [NSEvent mouseEventWithType:type location:NSZeroPoint modifierFlags:flags
                              timestamp:1 windowNumber:0 context:nil eventNumber:1 clickCount:1 pressure:1];
}
@interface NSMenu : NSObject
+ (NSInteger)menuTypeForEvent:(NSEvent *)event;
@end
@interface NSApplication : NSObject
- (NSEvent *)currentEvent;
- (id)_cursorRectCursor;
- (void)_setCurrentEvent:(NSEvent *)event;
+ (instancetype)sharedApplication;
- (void)finishLaunching;
- (id)nextEventMatchingMask:(NSUInteger)mask untilDate:(NSDate *)date
                     inMode:(NSString *)mode dequeue:(BOOL)dequeue;
@end
@interface NSWindow : NSObject
- (instancetype)initWithContentRect:(NSRect)rect styleMask:(NSUInteger)style
                            backing:(NSUInteger)store defer:(BOOL)defer;
- (void)setContentView:(id)view;
- (void)selectKeyViewFollowingView:(id)view;
- (void)selectKeyViewPrecedingView:(id)view;
- (BOOL)makeFirstResponder:(id)responder;
- (id)firstResponder;
- (int)keyViewSelectionDirection;
- (BOOL)registerScrollViewSeparatorTrackingAdapter:(id)adapter;
- (void)unregisterScrollViewSeparatorTrackingAdapter:(id)adapter;
- (id)inspectorBar;
- (void)setInspectorBar:(id)bar;
@end
@interface NSView : NSObject
- (instancetype)initWithFrame:(NSRect)frame;
- (NSWindow *)window;
- (void)addSubview:(id)view;
- (BOOL)becomeFirstResponder;
- (void)viewWillMoveToWindow:(NSWindow *)window;
@end
@interface Field : NSView
@property(nonatomic, weak) Field *next;
@property(nonatomic, weak) Field *previous;
@property(nonatomic) int direction;
@end
@implementation Field
- (BOOL)acceptsFirstResponder { return YES; }
- (id)nextValidKeyView { return self.next; }
- (id)previousValidKeyView { return self.previous; }
- (BOOL)becomeFirstResponder {
    self.direction = self.window.keyViewSelectionDirection;
    return [super becomeFirstResponder];
}
@end

static BOOL checkKeyViews(NSRect rect) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:rect styleMask:9 backing:2 defer:YES];
    NSView *host = [[NSView alloc] initWithFrame:rect];
    [window setContentView:host];
    Field *a = [[Field alloc] initWithFrame:rect], *b = [[Field alloc] initWithFrame:rect];
    [host addSubview:a];
    [host addSubview:b];
    a.next = b;
    b.previous = a;
    if (![window makeFirstResponder:a]) return NO;
    [window selectKeyViewPrecedingView:a];
    if (window.firstResponder != a) return NO;
    [window selectKeyViewFollowingView:a];
    if (window.firstResponder != b || b.direction != 1) return NO;
    [window selectKeyViewFollowingView:b];
    if (window.firstResponder != b) return NO;
    [window selectKeyViewPrecedingView:b];
    return window.firstResponder == a && a.direction == 2 && window.keyViewSelectionDirection == 0;
}

static unsigned frames, detached, released;
@interface Adapter : NSObject
@end
@implementation Adapter
- (NSRect)scrollViewFrame { ++frames; return NSMakeRect(0, 0, 20, 20); }
- (void)dealloc { ++released; }
@end
@interface Content : NSView
@end
@implementation Content
- (void)viewWillMoveToWindow:(NSWindow *)window {
    // QUIRK: WebKit unregisters during viewWillMoveToWindow:nil. The old
    // window's adapter set must still be valid at that point.
    if (!window && self.window) {
        if (released) {
            fprintf(stderr, "FAIL adapter released before view detached\n");
            exit(9);
        }
        [self.window unregisterScrollViewSeparatorTrackingAdapter:self];
        ++detached;
    }
    [super viewWillMoveToWindow:window];
}
- (NSRect)scrollViewFrame { return NSMakeRect(0, 0, 40, 40); }
@end
int main(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        [app finishLaunching];
        // QUIRK: WebKit restores this property when resending a key event.
        if ([app _cursorRectCursor]) return 15;
        NSEvent *original = [app currentEvent];
        NSEvent *left = mouseEvent(1, 0);
        if (!left) return 11;
        [app _setCurrentEvent:left];
        if ([app currentEvent] != left) return 12;
        [app _setCurrentEvent:original];
        if ([app currentEvent] != original) return 13;
        fprintf(stderr, "PASS current event replacement and restoration\n");
        // QUIRK: only secondary and Control-primary presses open a context menu.
        const NSUInteger control = 1u << 18;
        if ([NSMenu menuTypeForEvent:left] != 0 ||
            [NSMenu menuTypeForEvent:mouseEvent(3, 0)] != 1 ||
            [NSMenu menuTypeForEvent:mouseEvent(1, control)] != 1 ||
            [NSMenu menuTypeForEvent:mouseEvent(2, control)] != 0 ||
            [NSMenu menuTypeForEvent:mouseEvent(1, 1u << 17)] != 0 ||
            [NSMenu menuTypeForEvent:nil] != 0) return 14;
        fprintf(stderr, "PASS primary, secondary and Control-click classification\n");
        NSRect rect = NSMakeRect(0, 0, 100, 100);
        if (!checkKeyViews(rect)) return 15;
        fprintf(stderr, "PASS valid key views and missing neighbours\n");
        @autoreleasepool {
            NSWindow *window = [[NSWindow alloc] initWithContentRect:rect styleMask:9 backing:2 defer:YES];
            Content *view = [[Content alloc] initWithFrame:rect];
            [window setContentView:view];
            Adapter *adapter = [Adapter new];
            if (![window registerScrollViewSeparatorTrackingAdapter:view] ||
                ![window registerScrollViewSeparatorTrackingAdapter:adapter] ||
                ![window registerScrollViewSeparatorTrackingAdapter:adapter] || frames != 2) return 2;
            [window unregisterScrollViewSeparatorTrackingAdapter:nil];
        }
        for (int n = 0; n < 20 && !detached; ++n) {
            @autoreleasepool {
                [app nextEventMatchingMask:~(NSUInteger)0 untilDate:[NSDate dateWithTimeIntervalSinceNow:.05]
                                    inMode:NSDefaultRunLoopMode dequeue:YES];
            }
        }
        if (detached != 1 || released != 1) {
            fprintf(stderr, "detach count %u release count %u\n", detached, released);
            return 3;
        }
        NSWindow *first = [[NSWindow alloc] initWithContentRect:rect styleMask:9 backing:2 defer:YES];
        NSWindow *other = [[NSWindow alloc] initWithContentRect:rect styleMask:9 backing:2 defer:YES];
        // QUIRK: WebKit queries a window's own optional inspector bar.
        if ([first inspectorBar]) return 4;
        NSObject *bar = [NSObject new];
        [first setInspectorBar:bar];
        if ([first inspectorBar] != bar || [other inspectorBar]) return 5;
        [first setInspectorBar:nil];
        if ([first inspectorBar]) return 6;
        NSTextInputContext *a = [[NSTextInputContext alloc] initWithClient:first];
        NSTextInputContext *b = [[NSTextInputContext alloc] initWithClient:other];
        if (a.allowedInputSourceLocales) return 7;
        NSMutableArray *locales = [NSMutableArray arrayWithObject:@"da_DK"];
        a.allowedInputSourceLocales = locales;
        [locales removeAllObjects];
        if (![a.allowedInputSourceLocales isEqual:@[@"da_DK"]] || b.allowedInputSourceLocales) return 8;
        a.allowedInputSourceLocales = nil;
        if (a.allowedInputSourceLocales) return 10;
        fprintf(stderr, "PASS per-context input locale copy and reset\n");
        fprintf(stderr, "PASS window detach and optional inspector bar\n");
    }
    return 0;
}
