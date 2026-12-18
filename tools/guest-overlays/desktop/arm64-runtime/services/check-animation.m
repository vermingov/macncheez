// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import "../../../rate/Rate.h"
#include <stdio.h>
@interface CAAnimation : NSObject
@property uint32_t highFrameRateReason;
@property CAFrameRateRange preferredFrameRateRange;
@end
@interface CAKeyframeAnimation : CAAnimation
@end

int main(void) {
    @autoreleasepool {
        CAAnimation *a = [CAKeyframeAnimation new], *b = [CAAnimation new];
        CAFrameRateRange range = CAFrameRateRangeMake(24, 120, 59.94f);
        if (!CAFrameRateRangeIsEqualToRange(a.preferredFrameRateRange, CAFrameRateRangeDefault)) return 1;
        a.preferredFrameRateRange = range;
        if (!CAFrameRateRangeIsEqualToRange(a.preferredFrameRateRange, range)) return 2;
        if (!CAFrameRateRangeIsEqualToRange(b.preferredFrameRateRange, CAFrameRateRangeDefault)) return 3;
        a.preferredFrameRateRange = CAFrameRateRangeDefault;
        if (!CAFrameRateRangeIsEqualToRange(a.preferredFrameRateRange, CAFrameRateRangeDefault)) return 4;
        a.highFrameRateReason = 0xff0099aa;
        b.highFrameRateReason = 2;
        if (a.highFrameRateReason != 0xff0099aa || b.highFrameRateReason != 2) return 5;
        puts("PASS per-animation frame rate preference");
    }
}
