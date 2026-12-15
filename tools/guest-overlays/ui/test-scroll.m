// SPDX-License-Identifier: GPL-3.0-or-later
#import "Panels.h"

// Direct calls into a private Xvfb fixture. No event queue or global input.
@interface TestWheel : NSObject
@property unsigned long phase, momentumPhase;
@property double scrollingDeltaY;
@end
@implementation TestWheel
- (double)scrollingDeltaX { return 0; }
- (signed char)hasPreciseScrollingDeltas { return 1; }
@end

void testGesture(DarlingScroll *view) {
    TestWheel *wheel = [TestWheel new];
    wheel.phase = 1; // began
    [view scrollWheel:(NSEvent *)wheel];
    wheel.phase = 4; // changed
    wheel.scrollingDeltaY = -12;
    [view scrollWheel:(NSEvent *)wheel];
    wheel.phase = 0;
    wheel.momentumPhase = 1;
    wheel.scrollingDeltaY = -4;
    [view scrollWheel:(NSEvent *)wheel];
    wheel.momentumPhase = 8; // ended
    wheel.scrollingDeltaY = 0;
    [view scrollWheel:(NSEvent *)wheel];
}
