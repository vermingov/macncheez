// SPDX-License-Identifier: GPL-3.0-or-later
#import "Utility.h"

@interface Stopwatch : Utility {
    NSTextField *display;
    NSTimeInterval elapsed, start;
    NSTimer *timer;
}
@end

@implementation Stopwatch
- (void)populate:(NSView *)view {
    display = field(view, @"00:00.00", NSMakeRect(12,82,334,70), 50, NO);
    [display setAlignment:NSTextAlignmentCenter];
    button(view,self,@"Start",NSMakeRect(18,18,155,48));
    [button(view,self,@"Reset",NSMakeRect(184,18,155,48)) setTag:1];
}
- (NSTimeInterval)now { return [[NSProcessInfo processInfo] systemUptime]; }
- (void)tick:(NSTimer *)sender {
    long ticks = (elapsed + (timer ? [self now]-start : 0)) * 100;
    [display setStringValue:[NSString stringWithFormat:@"%02ld:%02ld.%02ld",ticks/6000,ticks/100%60,ticks%100]];
}
- (void)press:(NSButton *)sender {
    if ([sender tag] == 1) {
        start = [self now];
        elapsed = 0;
    } else if (timer) {
        elapsed += [self now]-start;
        [timer invalidate];
        timer = nil;
        [sender setTitle:@"Start"];
    } else {
        start = [self now];
        timer = [NSTimer scheduledTimerWithTimeInterval:0.03 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
        [sender setTitle:@"Pause"];
    }
    [self tick:nil];
}
@end

int main(void) {
    @autoreleasepool { return runUtility([Stopwatch new], @"Stopwatch", 358, 170); }
}
