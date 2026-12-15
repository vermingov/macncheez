// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../FoundationABI.h"
extern NSString *const AXPrefersNonBlinkingTextInsertionIndicatorDidChangeNotification;
extern signed char AXPrefersNonBlinkingTextInsertionIndicator(void);
@interface NSNotificationCenter : NSObject
+ (instancetype)defaultCenter;
- (void)addObserver:(id)object selector:(SEL)action name:(NSString *)name object:(id)sender;
- (void)removeObserver:(id)object;
- (void)postNotificationName:(NSString *)name object:(id)sender;
@end
@interface NSUserDefaults : NSObject
+ (instancetype)standardUserDefaults;
- (id)objectForKey:(NSString *)key;
- (signed char)boolForKey:(NSString *)key;
- (void)setBool:(signed char)value forKey:(NSString *)key;
- (void)removeObjectForKey:(NSString *)key;
@end
