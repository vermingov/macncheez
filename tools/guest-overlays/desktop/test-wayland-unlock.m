// Run on a single display with pointer constraints and relative motion.
// See README.md for the two-drag sequence and the offset control.
#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

static int hover, pressed, released, drags, moves, clicks, errors;
static unsigned earlyMask;
static double totalX, totalY;
static double releaseTime;
static CGPoint anchor;
static BOOL restore, offset;

@interface TrackView : NSView
@end

@implementation TrackView
- (void)rightMouseDown:(NSEvent *)event {
    pressed++;
    NSPoint location = [NSEvent mouseLocation];
    anchor = CGPointMake(location.x, NSHeight([[NSScreen mainScreen] frame]) - location.y);
    if (!getenv("KEEP_CURSOR"))
        [NSCursor hide];
    errors += CGAssociateMouseAndMouseCursorPosition(false) != kCGErrorSuccess;
}

- (void)rightMouseDragged:(NSEvent *)event {
    drags++;
    totalX += [event deltaX];
    totalY += [event deltaY];
    // Test a visible cursor displaced from the compositor's lock anchor.
    if (getenv("LOCK_WARP")) {
        errors += CGWarpMouseCursorPosition(CGPointMake(anchor.x + 64, anchor.y - 32)) != kCGErrorSuccess;
        return;
    }
    errors += CGWarpMouseCursorPosition(anchor) != kCGErrorSuccess;
}

- (void)rightMouseUp:(NSEvent *)event {
    released++;
    releaseTime = CFAbsoluteTimeGetCurrent();
    errors += CGAssociateMouseAndMouseCursorPosition(true) != kCGErrorSuccess;
    if (!getenv("KEEP_CURSOR"))
        [NSCursor unhide];
    if (restore) {
        CGPoint target = anchor;
        if (offset)
            target.x += 10;
        errors += CGWarpMouseCursorPosition(target) != kCGErrorSuccess;
    }
}

- (void)mouseMoved:(NSEvent *)event {
    if (!pressed)
        hover++;
    if (released == 0 || released > 2 || pressed != released)
        return;
    if (fabs([NSEvent mouseLocation].x - anchor.x) < 2)
        return;
    moves++;
    if (CFAbsoluteTimeGetCurrent() - releaseTime < 0.21)
        earlyMask |= 1u << (released - 1);
}

- (void)mouseDown:(NSEvent *)event {
    clicks++;
}
@end

int main(void) {
    @autoreleasepool {
        restore = getenv("RESTORE") != NULL;
        offset = restore && getenv("OFFSET") != NULL;
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSWindow *win = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 800, 600)
                                                   styleMask:NSTitledWindowMask
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
        BOOL automatic = getenv("AUTO_MOTION") != NULL;
        if (!automatic)
            [win setAcceptsMouseMovedEvents:YES];
        [win setContentView:[[[TrackView alloc] initWithFrame:[[win contentView] bounds]] autorelease]];
        [win makeKeyAndOrderFront:nil];
        [app finishLaunching];
        fprintf(stderr, "TEST ready\n");
        double end = CFAbsoluteTimeGetCurrent() + 15;
        while (!clicks && CFAbsoluteTimeGetCurrent() < end) {
            @autoreleasepool {
                NSEvent *event = [app nextEventMatchingMask:NSAnyEventMask
                                                  untilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]
                                                     inMode:NSDefaultRunLoopMode dequeue:YES];
                if (event)
                    [app sendEvent:event];
                [app updateWindows];
            }
        }
        printf("TEST total=%.9g,%.9g\n", totalX, totalY);
        printf("TEST hover=%d accepts=%d\n", hover, [win acceptsMouseMovedEvents]);
        if (automatic && (!hover || ![win acceptsMouseMovedEvents]))
            errors++;
        printf("TEST pressed=%d released=%d drags=%d moves=%d earlyMask=%u clicks=%d errors=%d\n",
               pressed, released, drags, moves, earlyMask, clicks, errors);
        return !(pressed == 2 && released == 2 && drags >= 2 && clicks == 1 && errors == 0 &&
                 moves >= 2 && earlyMask == (offset ? 0u : 3u));
    }
}
