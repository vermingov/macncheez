// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "FoundationABI.h"

typedef unsigned long NSHorizontalDirections;
typedef unsigned long NSVerticalDirections;
enum {
    NSHorizontalDirectionsLeft = 1, NSHorizontalDirectionsRight = 2,
    NSHorizontalDirectionsAll = NSHorizontalDirectionsLeft | NSHorizontalDirectionsRight,
    NSVerticalDirectionsUp = 1, NSVerticalDirectionsDown = 2,
    NSVerticalDirectionsAll = NSVerticalDirectionsUp | NSVerticalDirectionsDown
};
@interface NSCursor : NSObject
+ (NSCursor *)resizeLeftCursor;
+ (NSCursor *)resizeRightCursor;
+ (NSCursor *)resizeLeftRightCursor;
+ (NSCursor *)resizeUpCursor;
+ (NSCursor *)resizeDownCursor;
+ (NSCursor *)resizeUpDownCursor;
- (void)set;
+ (NSCursor *)currentCursor;
@end
@interface NSCursor (DividerCursors)
+ (NSCursor *)columnResizeCursor;
+ (NSCursor *)rowResizeCursor;
+ (NSCursor *)columnResizeCursorInDirections:(NSHorizontalDirections)directions;
+ (NSCursor *)rowResizeCursorInDirections:(NSVerticalDirections)directions;
@end
