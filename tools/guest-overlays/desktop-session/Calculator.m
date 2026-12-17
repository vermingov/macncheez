// SPDX-License-Identifier: GPL-3.0-or-later
#import "Utility.h"

@interface Calculator : Utility {
    NSTextField *display;
    double left;
    int op;
    BOOL fresh;
}
@end

@implementation Calculator
- (void)populate:(NSView *)view {
    display = field(view, @"0", NSMakeRect(14,330,302,52), 34, NO);
    [display setAlignment:NSTextAlignmentRight];
    NSArray *keys = @[@"C", @"±", @"%", @"÷", @"7", @"8", @"9", @"×", @"4", @"5", @"6", @"−",
                      @"1", @"2", @"3", @"+", @"0", @".", @"⌫", @"="];
    for (int i=0; i<20; ++i) {
        NSButton *b = button(view,self,[keys objectAtIndex:i],NSMakeRect(13+77*(i%4),266-63*(i/4),73,60));
        [b setTag:i];
    }
}
- (void)press:(NSButton *)sender {
    int key = (int)[sender tag];
    NSString *s = [display stringValue];
    double x = [s doubleValue];
    if (key == 0 || [s isEqualToString:@"Error"]) {
        fresh = YES;
        op = 0;
        [display setStringValue:@"0"];
        if (key == 0) return;
        s = @"0";
        x = 0;
    }
    if (key == 1) x = -x;
    else if (key == 2) x /= 100;
    else if (key == 18) {
        [display setStringValue:(fresh || [s length] <= 1) ? @"0" : [s substringToIndex:[s length]-1]];
        return;
    } else if (key%4 != 3) {
        if (fresh) s = @"0";
        if (key == 17 && [s rangeOfString:@"."].location != NSNotFound) return;
        if ([s isEqualToString:@"0"] && key != 17) s = @"";
        if ([s length] < 13) [display setStringValue:[s stringByAppendingString:[sender title]]];
        fresh = NO;
        return;
    } else {
        if (!fresh && op) {
            switch (op) {
                case 3: if (x==0) { [display setStringValue:@"Error"]; op=0; fresh=YES; return; }
                        x = left/x; break;
                case 7: x *= left; break;
                case 11: x = left-x; break;
                case 15: x += left; break;
            }
        }
        left = x;
        op = key == 19 ? 0 : key;
        fresh = YES;
    }
    [display setStringValue:[NSString stringWithFormat:@"%.11g", x]];
}
@end

int main(void) {
    @autoreleasepool { return runUtility([Calculator new], @"Calculator", 330, 395); }
}
