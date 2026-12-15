// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
@interface NSObject (Permission)
+ (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
- (id)copy;
@end
@interface NSString (Permission)
@property(readonly) unsigned long length;
@end
@interface NSBundle : NSObject
+ (instancetype)mainBundle;
- (id)objectForInfoDictionaryKey:(NSString *)key;
@end
typedef long dispatch_once_t;
typedef struct dispatch_queue_s *dispatch_queue_t;
extern void dispatch_once(dispatch_once_t *, void (^)(void));
extern dispatch_queue_t dispatch_queue_create(const char *, void *);
extern void dispatch_async(dispatch_queue_t, void (^)(void));
typedef unsigned long CFOptionFlags;
typedef const struct __CFString *CFStringRef;
enum { kCFUserNotificationCautionAlertLevel = 2,
       kCFUserNotificationCancelResponse = 3,
       kCFUserNotificationAlternateResponse = 1 };
extern int CFUserNotificationDisplayAlert(double, CFOptionFlags, const void *,
    const void *, const void *, CFStringRef, CFStringRef, CFStringRef,
    CFStringRef, CFStringRef, CFOptionFlags *);
