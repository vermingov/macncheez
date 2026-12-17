// Run only in a disposable compositor. Verify the protocol trace as well as the window state.
#import <AppKit/AppKit.h>
#include <stdio.h>

static BOOL waitForFullscreen(NSWindow *window, BOOL expected) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:3];
    do {
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        if ((([window styleMask] & NSWindowStyleMaskFullScreen) != 0) == expected)
            return YES;
    } while ([deadline timeIntervalSinceNow] > 0);
    return NO;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 640, 480)
                                                      styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskResizable
                                                        backing:NSBackingStoreBuffered defer:NO];
        [window setCollectionBehavior:NSWindowCollectionBehaviorFullScreenPrimary];
        [NSApp finishLaunching];
        [window makeKeyAndOrderFront:nil];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.6]];
        for (int i = 0; i < 2; i++) {
            [window toggleFullScreen:nil];
            if (!waitForFullscreen(window, YES)) return 1;
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.4]];
            [window toggleFullScreen:nil];
            if (!waitForFullscreen(window, NO)) return 2;
            fprintf(stderr, "TEST fullscreen cycle %d complete\n", i + 1);
        }
        return 0;
    }
}
