// SPDX-License-Identifier: GPL-3.0-or-later
#import "FoundationABI.h"
#import "modules/Bundle.h"
@interface NSBundle (LocalizedLookup)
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

@interface NSString (Encoded)
- (instancetype)initWithBytes:(const void *)bytes length:(unsigned long)length encoding:(unsigned long)encoding;
- (const char *)UTF8String;
- (unsigned long)lengthOfBytesUsingEncoding:(unsigned long)encoding;
@end
@interface NSArray : NSObject
- (id)firstObject;
@end
@interface NSMutableArray : NSArray
- (void)addObject:(id)value;
@end
@interface NSBundle (Locales)
- (NSArray *)localizations;
@end
extern NSArray *CFBundleCopyLocalizationsForPreferences(NSArray *, NSArray *) __attribute__((ns_returns_retained));

@implementation GuestLanguages {
    NSMutableArray *_preferences;
}
- (void)append:(NSString *)identifier {
    if (!_preferences) _preferences = [NSMutableArray new];
    [_preferences addObject:identifier];
}
- (NSString *)preferredForBundle:(NSBundle *)bundle {
    NSArray *available = bundle.localizations;
    if (!available || !_preferences) return 0;
    return [CFBundleCopyLocalizationsForPreferences(available, _preferences) firstObject];
}
@end

enum { UTF8 = 4 };
NSString *GuestString(const unsigned char *bytes, unsigned long count) {
    return count ? [[NSString alloc] initWithBytes:bytes length:count encoding:UTF8] : @"";
}
const unsigned char *GuestUTF8(NSString *string) {
    return (const unsigned char *)string.UTF8String;
}
unsigned long GuestLength(NSString *string) {
    return [string lengthOfBytesUsingEncoding:UTF8];
}
NSString *GuestLookup(NSBundle *bundle, NSString *key, NSString *value,
                      NSString *table, GuestLanguages *languages) {
    return [bundle localizedStringForKey:key value:value table:table
        localization:[languages preferredForBundle:bundle]];
}
