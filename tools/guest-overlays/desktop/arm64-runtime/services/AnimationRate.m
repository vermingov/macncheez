// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "../../../rate/Rate.h"

// https://developer.apple.com/documentation/quartzcore/caanimation/preferredframeraterange
// The range is a preference on each individual animation. Keep the
// existing class layout and let the display choose the achievable rate.
@interface CAAnimation : NSObject
@end

@implementation CAAnimation (AnimationRate)
// WebKit declares this 32-bit property on CAAnimation in QuartzCoreSPI.h.
// https://github.com/darlinghq/darling-webkit/blob/5dd3f912c2337f4e64a07e95fc2a0950d3f9c334/Source/WebCore/PAL/pal/spi/cocoa/QuartzCoreSPI.h#L261-L268
static const char reasonKey;
- (uint32_t)highFrameRateReason {
    return [objc_getAssociatedObject(self, &reasonKey) unsignedIntValue];
}
- (void)setHighFrameRateReason:(uint32_t)reason {
    objc_setAssociatedObject(self, &reasonKey, @(reason), OBJC_ASSOCIATION_RETAIN);
}
static const char rateKey;
- (CAFrameRateRange)preferredFrameRateRange {
    NSData *value = objc_getAssociatedObject(self, &rateKey);
    CAFrameRateRange rate = CAFrameRateRangeDefault;
    if (value) [value getBytes:&rate length:sizeof(rate)];
    return rate;
}
- (void)setPreferredFrameRateRange:(CAFrameRateRange)rate {
    NSData *value = CAFrameRateRangeIsEqualToRange(rate, CAFrameRateRangeDefault)
        ? nil : [NSData dataWithBytes:&rate length:sizeof(rate)];
    objc_setAssociatedObject(self, &rateKey, value, OBJC_ASSOCIATION_RETAIN);
}
@end
