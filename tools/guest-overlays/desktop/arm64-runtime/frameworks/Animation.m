// SPDX-License-Identifier: GPL-3.0-or-later
#import "GuestViews.h"
@interface NSNumber : NSObject
+ (NSNumber *)numberWithDouble:(double)value;
@end
@interface NSArray : NSObject
+ (instancetype)arrayWithObjects:(const id[])objects count:(unsigned long)count;
@end
@interface CAKeyframeAnimation : NSObject
+ (instancetype)animationWithKeyPath:(NSString *)path;
@property(copy) NSArray *values, *keyTimes;
@property double duration;
@property float repeatCount;
@end
@interface CALayer : NSObject
- (void)removeAnimationForKey:(NSString *)key;
- (void)addAnimation:(CAKeyframeAnimation *)effect forKey:(NSString *)key;
@end
@interface NSImageView (Layers)
- (void)setWantsLayer:(signed char)value;
- (CALayer *)layer;
@end
void MCSymbolAnimation(NSImageView *view, int direction, long count, double delay, _Bool animated) {
    NSString *key = direction ? @"guest.bounce" : @"guest.pulse";
    if (!animated || count == 0) {
        [[view layer] removeAnimationForKey:key];
        return;
    }
    [view setWantsLayer:1];
    CAKeyframeAnimation *animation = [CAKeyframeAnimation
        animationWithKeyPath:direction ? @"transform.translation.y" : @"opacity"];
    double idle = direction ? 0.0 : 1.0;
    double peak = direction ? 4.0 * direction : 0.45;
    double interval = direction ? 0.42 : 0.8;
    animation.duration = interval + delay;
    double end = interval / animation.duration;
    animation.values =
        delay > 0 ? @[ @(idle), @(peak), @(idle), @(idle) ] : @[ @(idle), @(peak), @(idle) ];
    animation.keyTimes = delay > 0 ? @[ @0.0, @(end * 0.5), @(end), @1.0 ] : @[ @0.0, @0.5, @1.0 ];
    animation.repeatCount = count < 0 ? __FLT_MAX__ : (float)count;
    [[view layer] addAnimation:animation forKey:key];
}

// Export the observer key through AppKit's Swift re-export. Actual launch
// delivery still depends on the guest workspace notification service.
NSString *const NSWorkspaceWillLaunchApplicationNotification =
    @"NSWorkspaceWillLaunchApplicationNotification";
