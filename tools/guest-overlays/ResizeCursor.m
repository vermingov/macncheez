// SPDX-License-Identifier: GPL-3.0-or-later
#import "ResizeCursor.h"

@implementation NSCursor (DividerCursors)
+ (NSCursor *)columnResizeCursor {
    return [self resizeLeftRightCursor];
}
+ (NSCursor *)rowResizeCursor {
    return [self resizeUpDownCursor];
}
// The legacy named cursors already have shared instances and backend mappings.
// GUESS: for a mask without recognized directions use the axis default.
// AppKit documents left/right/both and up/down/both only.
+ (NSCursor *)columnResizeCursorInDirections:(NSHorizontalDirections)directions {
    switch (directions & NSHorizontalDirectionsAll) {
        case NSHorizontalDirectionsLeft: return [self resizeLeftCursor];
        case NSHorizontalDirectionsRight: return [self resizeRightCursor];
        default: return [self columnResizeCursor];
    }
}
+ (NSCursor *)rowResizeCursorInDirections:(NSVerticalDirections)directions {
    switch (directions & NSVerticalDirectionsAll) {
        case NSVerticalDirectionsUp: return [self resizeUpCursor];
        case NSVerticalDirectionsDown: return [self resizeDownCursor];
        default: return [self rowResizeCursor];
    }
}
@end
