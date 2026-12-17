// SPDX-License-Identifier: GPL-3.0-or-later
// Run in a disposable compositor. See README.md for the corresponding pixel check.
#import <AppKit/AppKit.h>
#import <QuartzCore/CALayer.h>
#import <QuartzCore/CALayerContext.h>
#include <stdio.h>

// Inspect the framework-owned context through Cocotron's internal accessor.
@interface CALayer (ContextTest)
- (CALayerContext *)_context;
@end

static BOOL opacityIs(CGLContextObj gl, GLint expected) {
    GLint value = -1;
    return gl && CGLGetParameter(gl, kCGLCPSurfaceOpacity, &value) == kCGLNoError &&
           value == expected;
}

// A client that requests alpha storage still gets an opaque surface by default.
static BOOL clientRemainsOpaque(void) {
    const CGLPixelFormatAttribute attributes[] = {kCGLPFAAlphaSize, 8, 0};
    CGLPixelFormatObj format = NULL;
    CGLContextObj gl = NULL;
    GLint screens = 0;
    if (CGLChoosePixelFormat(attributes, &format, &screens) != kCGLNoError)
        return NO;
    BOOL ok = CGLCreateContext(format, NULL, &gl) == kCGLNoError && opacityIs(gl, 1);
    if (gl) CGLReleaseContext(gl);
    CGLReleasePixelFormat(format);
    return ok;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
            NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable |
            NSWindowStyleMaskFullSizeContentView;
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 480, 320)
                                                     styleMask:style backing:NSBackingStoreBuffered defer:NO];
        [window setTitle:@"LayerTransparency"];
        [window setTitlebarAppearsTransparent:YES];
        [window setBackgroundColor:[NSColor redColor]];
        [NSApp finishLaunching];
        [window makeKeyAndOrderFront:nil];
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.4]];

        // Transition after presentation. Controls now overlap the white layer,
        // so their transparent corners must show white instead of black or red.
        [[window contentView] setWantsLayer:YES];
        [[[window contentView] layer] setBackgroundColor:[[NSColor whiteColor] CGColor]];
        [window display];
        BOOL transparent = YES;
        for (NSWindowButton i = NSWindowCloseButton; i <= NSWindowZoomButton; ++i) {
            CALayer *layer = [[window standardWindowButton:i] layer];
            if (!opacityIs([[layer _context] glContext], 0)) transparent = NO;
        }
        BOOL opaque = clientRemainsOpaque();
        printf("ready: transparent controls=%d, opaque client=%d\n", transparent, opaque);
        fflush(stdout);
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:2]];
        [window orderOut:nil];
        [window release];
        return transparent && opaque ? 0 : 1;
    }
}
