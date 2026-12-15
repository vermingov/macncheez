// SPDX-License-Identifier: GPL-3.0-or-later
#import "Panels.h"

extern NSString *NSRunLoopCommonModes;
@interface NSRunLoop : NSObject
+ (instancetype)mainRunLoop;
- (void)addTimer:(NSTimer *)timer forMode:(NSString *)mode;
@end
@interface NSTimer (Playback)
+ (instancetype)timerWithTimeInterval:(double)seconds target:(id)target selector:(SEL)action
                             userInfo:(id)info repeats:(signed char)repeat;
@end
@interface DarlingFrameTarget : NSObject
@property(copy) AnimationStep step;
@end
@implementation DarlingFrameTarget
- (void)tick:(NSTimer *)timer {
    if (!self.step(CACurrentMediaTime())) [timer invalidate];
}
@end

NSTimer *startAnimationTimer(AnimationStep step) {
    DarlingFrameTarget *target = [DarlingFrameTarget new];
    target.step = step;
    NSTimer *timer = [NSTimer timerWithTimeInterval:1.0 / 60 target:target
        selector:@selector(tick:) userInfo:0 repeats:1];
    [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
    return timer;
}
