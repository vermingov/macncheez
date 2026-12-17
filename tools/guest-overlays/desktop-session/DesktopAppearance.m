// SPDX-License-Identifier: GPL-3.0-or-later
// Built against MacnCheez's AppKit only, for the desktop's private prefix.
#import <AppKit/AppKit.h>
#import <CoreFoundation/CoreFoundation.h>

// Cocotron's in-window main menu lives above the content view. It should
// inherit the window's appearance like an ordinary AppKit menu.
@interface NSMenuView : NSView
@end
@interface NSMainMenuView : NSMenuView
@end

@implementation NSMainMenuView (DesktopAppearance)
- (NSAppearance *)effectiveAppearance {
    return [[self window] effectiveAppearance] ?: [NSApp effectiveAppearance];
}
@end

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"
@implementation NSColor (DesktopMenuMaterial)
+ (NSColor *)mainMenuBarColor {
    return [NSColor menuBackgroundColor];
}
@end

#pragma clang diagnostic pop

@interface MCFrameAppearance : NSObject
@end

@implementation MCFrameAppearance
+ (void)load {
    @autoreleasepool {
        [[NSNotificationCenter defaultCenter] addObserver:self
            selector:@selector(ready:) name:NSApplicationDidFinishLaunchingNotification object:nil];
    }
}

+ (void)ready:(NSNotification *)note {
    [NSApp addObserver:(id)self forKeyPath:@"effectiveAppearance" options:0 context:NULL];
}

+ (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object
                       change:(NSDictionary *)change context:(void *)context {
    // Defer until AppKit has finished notifying views of the new appearance.
    [self performSelectorOnMainThread:@selector(redrawFrames:) withObject:nil waitUntilDone:NO];
}

+ (void)redrawFrames:(id)unused {
    for (NSWindow *window in [NSApp windows]) {
        if (![window isVisible]) continue;
        NSView *frame = [[window contentView] superview];
        [frame setNeedsDisplay:YES];
        for (NSView *child in [frame subviews]) {
            [child setNeedsDisplay:YES];
        }
        [window displayIfNeeded];
    }
}
@end
