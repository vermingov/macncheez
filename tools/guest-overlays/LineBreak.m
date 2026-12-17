// SPDX-License-Identifier: GPL-3.0-or-later
#import "FoundationABI.h"
extern id objc_getAssociatedObject(id, const void *);
extern void objc_setAssociatedObject(id, const void *, id, unsigned long);
@interface NSNumber : NSObject
+ (NSNumber *)numberWithUnsignedLong:(unsigned long)value;
- (unsigned long)unsignedLongValue;
@end
@class NSTextContainer;
@interface NSLayoutManager : NSObject
- (void)textContainerChangedGeometry:(NSTextContainer *)container;
@end
@interface NSTextContainer : NSObject
- (NSLayoutManager *)layoutManager;
@end

// Default to word wrapping (0). Changing the last line's break mode
// invalidates the layout just like changing the line fragment padding.
static char lineBreakKey;
@implementation NSTextContainer (LineBreaking)
- (unsigned long)lineBreakMode {
    return [objc_getAssociatedObject(self, &lineBreakKey) unsignedLongValue];
}
- (void)setLineBreakMode:(unsigned long)mode {
    if (mode == self.lineBreakMode) return;
    objc_setAssociatedObject(self, &lineBreakKey, [NSNumber numberWithUnsignedLong:mode], 1);
    [[self layoutManager] textContainerChangedGeometry:self];
}
@end
