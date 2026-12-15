// SPDX-License-Identifier: GPL-3.0-or-later
#import "Panels.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
@interface NSEvent : NSObject
+ (instancetype)mouseEventWithType:(unsigned long)type location:(CGPoint)point
                     modifierFlags:(unsigned long)flags window:(NSWindow *)window deltaY:(double)y;
@end
@interface NSObject (FixtureOwner)
- (void)mouseEntered:(NSEvent *)event;
- (void)mouseMoved:(NSEvent *)event;
- (void)mouseExited:(NSEvent *)event;
- (NSCursor *)cursor;
@end

// Walk only this test's mounted surfaces and call the registered tracking
// owners directly. No events are posted to a window or application queue.
static inline int checkTracking(NSView *view, int step, CGPoint point) {
    int count = 0;
    if ([view isKindOfClass:[DarlingTrackingSurface class]]) {
        if ([view hitTest:point]) return -100;
        NSArray *areas = [view trackingAreas];
        for (long i = 0; i < [areas count]; ++i) {
            NSTrackingArea *area = (NSTrackingArea *)[areas objectAtIndex:i];
            if (step == 0) {
                if (([area options] & 4) && [[area owner] cursor] == [NSCursor pointingHandCursor]) count++;
                continue;
            }
            if (!([area options] & 1)) continue;
            if (step == 2 && !([area options] & 2)) continue;
            CGPoint location = [view convertPoint:point toView:0];
            NSEvent *event = [NSEvent mouseEventWithType:5 location:location modifierFlags:0
                                                 window:[view window] deltaY:0];
            id owner = [area owner];
            if (step == 1) [owner mouseEntered:event];
            if (step == 2) [owner mouseMoved:event];
            if (step == 3) [owner mouseExited:event];
            count++;
        }
    }
    NSArray *children = [view subviews];
    for (long i = 0; i < [children count]; ++i)
        count += checkTracking([children objectAtIndex:i], step, point);
    return count;
}

@interface NSView (FixtureGestures)
- (NSArray *)gestureRecognizers;
@end
@interface NSEvent (FixtureTap)
+ (instancetype)mouseEventWithType:(unsigned long)type location:(CGPoint)point
    modifierFlags:(unsigned long)flags window:(NSWindow *)window clickCount:(long)count
    deltaX:(double)x deltaY:(double)y;
@end
@interface NSObject (FixtureTap)
- (void)mouseDown:(NSEvent *)event;
- (void)mouseUp:(NSEvent *)event;
@end
static inline long tapHostedView(NSView *view, CGPoint point) {
    CGPoint location = [view convertPoint:point toView:0];
    NSArray *recognizers = [view gestureRecognizers];
    for (long type = 1; type <= 2; type++) {
        NSEvent *event = [NSEvent mouseEventWithType:type location:location modifierFlags:0
                                    window:[view window] clickCount:1 deltaX:0 deltaY:0];
        for (long i = 0; i < [recognizers count]; i++) {
            id recognizer = [recognizers objectAtIndex:i];
            if (type == 1) [recognizer mouseDown:event];
            else [recognizer mouseUp:event];
        }
    }
    return [recognizers count];
}
