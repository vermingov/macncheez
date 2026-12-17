// SPDX-License-Identifier: GPL-3.0-or-later
// Exercise both menus and their shortcuts. No shell is started. Only the
// fixture below enters the disposable guest's private pasteboard.
#import <AppKit/AppKit.h>
#import "iTerm/PTYTextView.h"
#import "iTerm/VT100Terminal.h"
#import "iTerm/VT100Screen.h"
#import "iTerm/PTYSession.h"
#import "iTermApplication.h"
#include <stdio.h>
static NSString *const plain = @"alpha beta && \"gamma\" | delta";
static NSString *const escaped = @"alpha\\ beta\\ &&\\ \\\"gamma\\\"\\ |\\ delta";
static NSString *output;
@interface Capture : PTYSession
@end
@implementation Capture
- (void)writeTask:(NSData *)data {
    output = [[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] autorelease];
}
@end
static int assertPaste(NSString *action, BOOL escape) {
    BOOL ok = [output isEqual:escape ? escaped : plain];
    fprintf(stderr, "%s: %s (%s)\n", [action UTF8String], ok ? "PASS" : "FAIL",
            [output isEqual:plain] ? "plain" : [output isEqual:escaped] ? "escaped" : "other");
    output = nil;
    return ok ? 0 : 1;
}
@interface PTYTextView (GridTest)
- (int)drawGridRun:(screen_char_t *)cells count:(int)count color:(int)color x:(float)x y:(float)y;
@end

static int checkGrid(PTYTextView *view) {
    NSFont *font = [NSFont userFixedPitchFontOfSize:12];
    [view setFont:font nafont:font];
    CGFloat width = [@"WWWW" sizeWithAttributes:@{NSFontAttributeName:font}].width / 4;
    [view setCharWidth:width];
    [view setLineHeight:18];
    [view setFGColor:[NSColor whiteColor]];
    NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(100, 40)];
    [image lockFocus];
    // Like VT100Screen, keep one sentinel cell past the visible row.
    screen_char_t cells[5] = {0};
    for (int i = 0; i < 4; i++) {
        cells[i].ch = 'A' + i;
        cells[i].fg_color = DEFAULT_FG_COLOR_CODE;
    }
    int (^length)(screen_char_t *) = ^int(screen_char_t *line) {
        return [view drawGridRun:line count:4 color:DEFAULT_FG_COLOR_CODE x:0 y:0];
    };
    BOOL ok = length(cells) == 4;
    cells[2].fg_color |= UNDER_MASK;
    ok &= length(cells) == 2 && [view drawGridRun:cells+2 count:2 color:DEFAULT_FG_COLOR_CODE x:0 y:0] == 0;
    cells[2].fg_color = DEFAULT_FG_COLOR_CODE;
    cells[2].ch = 0xffff;
    ok &= length(cells) == 0;
    cells[2].ch = 0x00e6;
    ok &= length(cells) == 2;
    [view setCharWidth:width + 1];
    ok &= length(cells) == 0;
    [image unlockFocus];
    [image release];
    fprintf(stderr, "Terminal grid and fallback paths: %s\n", ok ? "PASS" : "FAIL");
    return !ok;
}

int main(void) {
    @autoreleasepool {
        [iTermApplication sharedApplication];
        if (![NSBundle loadNibNamed:@"MainMenu" owner:NSApp]) return 2;
        NSMenu *edit = [[[NSApp mainMenu] itemWithTitle:@"Edit"] submenu];
        if (!edit) return 3;
        Capture *capture = [Capture new];
        [[capture TERMINAL] setEncoding:NSUTF8StringEncoding];
        PTYTextView *view = [[PTYTextView alloc] initWithFrame:NSMakeRect(0, 0, 100, 100)];
        [view setDelegate:capture];
        NSPasteboard *p = [NSPasteboard generalPasteboard];
        [p declareTypes:@[NSStringPboardType] owner:nil];
        if (![p setString:plain forType:NSStringPboardType]) return 4;
        [edit setAutoenablesItems:NO];
        int fails = 0, count = 0;
        for (NSMenuItem *item in [edit itemArray]) {
            if ([item action] != @selector(paste:)) continue;
            [item setTarget:view];
            [item setEnabled:YES];
            [edit performActionForItemAtIndex:[edit indexOfItem:item]];
            fails += assertPaste([item title], [item keyEquivalentModifierMask] & NSAlternateKeyMask ? YES : NO);
            count++;
        }
        if (count != 2) return 5;
        for (int i = 0; i < 2; i++) {
            NSEvent *event = [NSEvent keyEventWithType:NSKeyDown location:NSZeroPoint
                modifierFlags:NSCommandKeyMask | (i ? NSAlternateKeyMask : 0)
                timestamp:0 windowNumber:0 context:nil characters:@"v" charactersIgnoringModifiers:@"v"
                isARepeat:NO keyCode:9];
            [edit performKeyEquivalent:event];
            fails += assertPaste(i ? @"Command+Option+V" : @"Command+V", i);
        }
        NSMenu *context = [view menuForEvent:nil];
        NSInteger index = [context indexOfItemWithTarget:nil andAction:@selector(paste:)];
        if (index < 0) return 6;
        [[context itemAtIndex:index] setTarget:view];
        [context performActionForItemAtIndex:index];
        fails += assertPaste(@"Context Paste", NO);
        [view paste:nil];
        fails += assertPaste(@"Middle-click paste", NO);
        fails += checkGrid(view);
        return fails ? 1 : 0;
    }
}
