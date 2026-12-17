// SPDX-License-Identifier: GPL-3.0-or-later
// Run the actual display APIs against a deterministic test-only screen.
// No physical monitor, desktop connection or user configuration is touched.
#import <CoreGraphics/CoreGraphics.h>
#import <CoreGraphics/CGSConnection.h>
#import <CoreGraphics/CGSScreen.h>
#include <stdio.h>

@interface DisplayFixture : NSObject {
    CGSScreen *_screen;
}
@end

@implementation DisplayFixture
- (instancetype)init {
    if ((self = [super init])) {
        _screen = [CGSScreen new];
        _screen.displayID = 1;
        _screen.modes = @[
            @{@"Width": @1280, @"Height": @720, @"Depth": @32, @"RefreshRate": @60},
            @{@"Width": @1920, @"Height": @1080, @"Depth": @32, @"RefreshRate": @60},
            @{@"Width": @800, @"Height": @600, @"Depth": @32, @"RefreshRate": @60},
        ];
        _screen.currentMode = 0;
    }
    return self;
}
- (NSArray *)createScreens {
    return [[NSArray alloc] initWithObjects:_screen, nil];
}
- (BOOL)changeMode:(NSDictionary *)mode forScreen:(NSUInteger)index {
    NSUInteger position = [_screen.modes indexOfObject:mode];
    if (index != 0 || position == NSNotFound)
        return NO;
    _screen.currentMode = position;
    return YES;
}
- (void)dealloc {
    [_screen release];
    [super dealloc];
}
@end

static DisplayFixture *fixture;

CGSConnectionID fixtureMain(void) {
    return 1;
}

CGSConnection *fixtureConnection(CGSConnectionID cid) {
    return cid == 1 ? (CGSConnection *)fixture : nil;
}

static size_t width(void) {
    CGDisplayModeRef mode = CGDisplayCopyDisplayMode(1);
    size_t result = mode ? CGDisplayModeGetWidth(mode) : 0;
    CGDisplayModeRelease(mode);
    return result;
}

int main(void) {
    @autoreleasepool {
        fixture = [DisplayFixture new];
        CFArrayRef modes = CGDisplayCopyAllDisplayModes(1, NULL);
        if (!modes || CFArrayGetCount(modes) != 3 || width() != 1280)
            return 1;
        CGDisplayModeRef next = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, 1);
        CGDisplayModeRef last = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, 2);
        if (CGDisplaySetDisplayMode(1, next, NULL) != kCGErrorSuccess || width() != 1920)
            return 2;
        if (CGDisplaySetDisplayMode(1, last, NULL) != kCGErrorSuccess || width() != 800)
            return 3;
        CGRestorePermanentDisplayConfiguration();
        if (width() != 1280)
            return 4;
        CGRestorePermanentDisplayConfiguration();
        if (width() != 1280)
            return 5;
        CFRelease(modes);
        [fixture release];
        fixture = nil;
    }
    puts("PASS display mode changes and restoration");
    return 0;
}
