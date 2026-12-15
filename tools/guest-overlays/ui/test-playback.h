// SPDX-License-Identifier: GPL-3.0-or-later
#import "Panels.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
@interface NSDate : NSObject
+ (instancetype)dateWithTimeIntervalSinceNow:(double)seconds;
@end
@interface NSRunLoop : NSObject
+ (instancetype)currentRunLoop;
- (void)runUntilDate:(NSDate *)date;
@end
static inline void playFrames(double seconds) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

extern void markTask(unsigned id, _Bool cancelled);
extern unsigned tasksSeen(_Bool cancelled);
