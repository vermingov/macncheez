// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../FoundationABI.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
#pragma clang assume_nonnull begin
@interface NSString (Preferences)
+ (instancetype)stringWithUTF8String:(const char *)text;
- (const char *)UTF8String;
@end
@interface NSUserDefaults : NSObject
+ (instancetype)standardUserDefaults;
- (instancetype)initWithSuiteName:(NSString *)suite;
- (id _Nullable)objectForKey:(NSString *)key;
- (void)setObject:(id)object forKey:(NSString *)key;
- (void)removeObjectForKey:(NSString *)key;
- (signed char)boolForKey:(NSString *)key;
- (double)doubleForKey:(NSString *)key;
- (NSString *_Nullable)stringForKey:(NSString *)key;
- (void)setBool:(signed char)value forKey:(NSString *)key;
- (void)setDouble:(double)value forKey:(NSString *)key;
@end
static inline NSUserDefaults *defaultPreferences(void) { return [NSUserDefaults standardUserDefaults]; }
static inline NSString *preferenceString(const char *text) { return [NSString stringWithUTF8String:text]; }
static inline const char *preferenceUTF8(NSString *text) { return [text UTF8String]; }
#pragma clang assume_nonnull end
@interface NSBundle : NSObject @end
