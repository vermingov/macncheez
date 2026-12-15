// SPDX-License-Identifier: GPL-3.0-or-later
#import "InsertionIndicator.h"
extern int puts(const char *);
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
@end
@interface NSWindow : NSObject
- (instancetype)initWithContentRect:(NSRect)rect styleMask:(unsigned long)style
                            backing:(unsigned long)backing defer:(BOOL)defer;
- (NSView *)contentView;
@end
@interface NSDate : NSObject
+ (instancetype)dateWithTimeIntervalSinceNow:(double)seconds;
@end
@interface NSRunLoop : NSObject
+ (instancetype)currentRunLoop;
- (void)runUntilDate:(NSDate *)date;
@end
@interface Observer : NSTextInsertionIndicator {
@public
    NSRect painted;
}
@end
@implementation Observer
- (void)fillInsertionRect:(NSRect)rect { painted = rect; }
@end
static BOOL draws(Observer *indicator) {
    indicator->painted = (NSRect){0};
    [indicator drawRect:indicator.bounds];
    return indicator->painted.size.height > 0;
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:(NSRect){{0,0},{80,60}}
                                                       styleMask:0 backing:2 defer:0];
        Observer *view = [[Observer alloc] initWithFrame:(NSRect){{0,0},{8,24}}];
        [window.contentView addSubview:view];
        if (!window || view.window != window || !view.color || !view.automaticModeOptions)
            return 1;
        view.displayMode = NSTextInsertionIndicatorDisplayModeVisible;
        NSColor *red = [NSColor redColor];
        view.color = red;
        if (!red || view.color != red || !draws(view) || view->painted.size.height != 24 ||
            view->painted.origin.x + view->painted.size.width / 2 != 4)
            return 2;
        view.displayMode = NSTextInsertionIndicatorDisplayModeHidden;
        view.color = 0;
        if (draws(view) || !view.color)
            return 3;
        view.displayMode = NSTextInsertionIndicatorDisplayModeAutomatic;
        if (!draws(view))
            return 4;
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.65]];
        if (draws(view))
            return 5;
        [view setFrame:(NSRect){{2,1},{1,15}}];
        if (!draws(view) || view->painted.size.width != 1 || view->painted.size.height != 15)
            return 6;
        [view removeFromSuperview];
        if (view.window)
            return 7;
        puts("AppKit caret centering, color, hidden mode, blinking and movement passed");
    }
    return 0;
}
