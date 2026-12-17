// SPDX-License-Identifier: GPL-3.0-or-later
// A process with no successful mode change has no mode to restore.
// https://developer.apple.com/documentation/coregraphics/quartz-display-services
#import <CoreGraphics/CoreGraphics.h>
#include <stdio.h>

int main(void) {
    @autoreleasepool {
        CGRestorePermanentDisplayConfiguration();
        if (CGDisplaySetDisplayMode(kCGNullDirectDisplay, NULL, NULL) == kCGErrorSuccess)
            return 1;
        if (CGDisplaySwitchToMode(kCGNullDirectDisplay, NULL) == kCGErrorSuccess)
            return 2;
        CGRestorePermanentDisplayConfiguration();
        CGRestorePermanentDisplayConfiguration();
    }
    puts("PASS display configuration");
    return 0;
}
