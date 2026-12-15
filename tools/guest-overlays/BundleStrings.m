// SPDX-License-Identifier: GPL-3.0-or-later
#import "FoundationABI.h"
@interface NSBundle : NSObject
- (const void *)_cfBundle;
- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)table;
@end
@interface NSAttributedString : NSObject
- (instancetype)initWithString:(NSString *)string;
@end
extern NSString *CFBundleCopyLocalizedStringForLocalization(const void *, NSString *, NSString *,
                                                            NSString *, NSString *) __attribute__((ns_returns_retained));

// The Darwin localization adapter in OpenSwiftUI supplies a language
// identifier when it has selected a bundle localization explicitly.
@implementation NSBundle (DarlingLocalizedStrings)
- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value
                            table:(NSString *)table localization:(NSString *)locale {
    if (!locale) return [self localizedStringForKey:key value:value table:table];
    return CFBundleCopyLocalizedStringForLocalization([self _cfBundle], key, value, table, locale);
}
- (NSAttributedString *)localizedAttributedStringForKey:(NSString *)key value:(NSString *)value
                                                 table:(NSString *)table localization:(NSString *)locale {
    NSString *string = [self localizedStringForKey:key value:value table:table localization:locale];
    return [[NSAttributedString alloc] initWithString:string];
}
- (NSAttributedString *)localizedAttributedStringForKey:(NSString *)key value:(NSString *)value
                                                 table:(NSString *)table {
    return [self localizedAttributedStringForKey:key value:value table:table localization:0];
}
@end
