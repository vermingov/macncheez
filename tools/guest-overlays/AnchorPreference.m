// SPDX-License-Identifier: GPL-3.0-or-later
#import "FoundationABI.h"
extern id objc_getAssociatedObject(id, const void *);
extern void objc_setAssociatedObject(id, const void *, id, unsigned long);
@interface NSObject (KVC)
- (void)setValue:(id)value forUndefinedKey:(NSString *)key;
- (id)valueForUndefinedKey:(NSString *)key;
@end
@interface NSString (Keys)
- (signed char)isEqualToString:(NSString *)other;
@end
@interface NSNumber : NSObject
+ (NSNumber *)numberWithBool:(signed char)value;
- (signed char)boolValue;
@end
@interface NSPopover : NSObject
@end

// QUIRK: NSPopover accepts a boolean arrow visibility preference via KVC.
// Reported on macOS (versions unspecified), tier 4 community observations:
// https://stackoverflow.com/questions/68744895/
// https://github.com/runbot-hq/run-bot/issues/1024
// Test: check-extensions.m, checkPopoverKey. The current backend already
// displays a borderless panel without an arrow. Preserve the preference,
// with no private selectors or changes to other classes' undefined keys.
static char hiddenArrow;
@implementation NSPopover (AnchorPreference)
- (void)setValue:(id)value forUndefinedKey:(NSString *)key {
    if ([key isEqualToString:@"shouldHideAnchor"]) {
        objc_setAssociatedObject(self, &hiddenArrow, [NSNumber numberWithBool:[value boolValue]], 1);
    } else {
        [super setValue:value forUndefinedKey:key];
    }
}
- (id)valueForUndefinedKey:(NSString *)key {
    if ([key isEqualToString:@"shouldHideAnchor"])
        return objc_getAssociatedObject(self, &hiddenArrow) ?: [NSNumber numberWithBool:0];
    return [super valueForUndefinedKey:key];
}
@end
