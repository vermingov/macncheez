// SPDX-License-Identifier: GPL-3.0-or-later
#import "ResizeCursor.h"
extern int puts(const char *);
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
@end

static int check(NSCursor *cursor, NSCursor *expected) {
    if (!cursor || cursor != expected) return 0;
    [cursor set];
    return [NSCursor currentCursor] == cursor;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        for (int i = 0; i < 16; ++i) {
            if (!check([NSCursor columnResizeCursor], [NSCursor resizeLeftRightCursor])) return 1;
            if (!check([NSCursor rowResizeCursor], [NSCursor resizeUpDownCursor])) return 2;
            if (!check([NSCursor columnResizeCursorInDirections:1], [NSCursor resizeLeftCursor])) return 3;
            if (!check([NSCursor columnResizeCursorInDirections:2], [NSCursor resizeRightCursor])) return 4;
            if (!check([NSCursor columnResizeCursorInDirections:3], [NSCursor columnResizeCursor])) return 5;
            if (!check([NSCursor rowResizeCursorInDirections:1], [NSCursor resizeUpCursor])) return 6;
            if (!check([NSCursor rowResizeCursorInDirections:2], [NSCursor resizeDownCursor])) return 7;
            if (!check([NSCursor rowResizeCursorInDirections:3], [NSCursor rowResizeCursor])) return 8;
        }
        if ([NSCursor columnResizeCursor] == [NSCursor rowResizeCursor]) return 9;
        puts("Column and row resize cursors, direction masks and active cursor changes passed");
    }
}
