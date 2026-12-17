// SPDX-License-Identifier: GPL-3.0-or-later
// Build without ARC against Foundation, AppKit and the real WebKit.
// No QuickLookUI link here. The first client of the preview menu can be
// WebKit itself, when it releases its immediate action controller.
#import <AppKit/AppKit.h>
#import <WebKit/WebKit.h>
#include <assert.h>
#include <stdio.h>

static void pump(NSTimeInterval seconds) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([deadline timeIntervalSinceNow] > 0) {
        @autoreleasepool {
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                     beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        }
    }
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        @autoreleasepool {
            WKWebView *view = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, 420, 300)];
            assert(view);
            [view loadHTMLString:@"<p>Preview lifecycle</p>" baseURL:nil];
            pump(2);
            [view release];
        }
        pump(3);
        assert(NSClassFromString(@"QLPreviewMenuItem"));
        puts("PASS WebKit preview teardown");
    }
}
