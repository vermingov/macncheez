// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../FoundationABI.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
#pragma clang assume_nonnull begin
@interface NSBundle : NSObject
@end
@interface GuestLanguages : NSObject
- (void)append:(NSString *)identifier;
@end
extern NSString *GuestString(const unsigned char * _Nullable bytes, unsigned long count);
extern const unsigned char *GuestUTF8(NSString *string);
extern unsigned long GuestLength(NSString *string);
extern NSString *GuestLookup(NSBundle *bundle, NSString *key, NSString * _Nullable value,
    NSString * _Nullable table, GuestLanguages *languages);
#pragma clang assume_nonnull end
