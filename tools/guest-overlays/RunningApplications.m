// SPDX-License-Identifier: GPL-3.0-or-later
#import "RunningApplications.h"
#include <limits.h>

extern int proc_listallpids(void *, int);
extern void *calloc(unsigned long, unsigned long);
extern void free(void *);
extern void qsort(void *, unsigned long, unsigned long, int (*)(const void *, const void *));
extern NSString *NSRunLoopCommonModes;
@interface NSMutableArray : NSArray
- (void)addObject:(id)app;
- (NSArray *)copy;
@end
@interface NSTimer : NSObject
+ (instancetype)timerWithTimeInterval:(double)seconds target:(id)target selector:(SEL)action
                             userInfo:(id)info repeats:(signed char)repeat;
@end
@interface NSRunLoop : NSObject
+ (instancetype)mainRunLoop;
- (void)addTimer:(NSTimer *)timer forMode:(NSString *)mode;
@end
@interface NSWorkspace (ChangeNotifications)
- (void)willChangeValueForKey:(NSString *)key;
- (void)didChangeValueForKey:(NSString *)key;
@end
@interface MacWorkspace : NSWorkspace
@end

// Follow Cocotron's NSRunningApplication filtering, which checks the guest
// window server registry. Numeric PID order keeps the surviving apps stable.
static int comparePID(const void *lhs, const void *rhs) {
    int a = *(const int *)lhs, b = *(const int *)rhs;
    return (a > b) - (a < b);
}

static NSArray *snapshot(void) {
    int count = proc_listallpids(0, 0);
    if (count < 1 || count > INT_MAX / (int)sizeof(int) - 32) return 0;
    int capacity = count + 32;
    int *pids = calloc(capacity, sizeof(*pids));
    if (!pids) return 0;
    count = proc_listallpids(pids, capacity * sizeof(*pids));
    if (count < 1 || count >= capacity) {
        free(pids);
        return 0;
    }
    qsort(pids, count, sizeof(*pids), comparePID);
    NSMutableArray *apps = [NSMutableArray new];
    for (int i = 0; i < count; ++i) {
        if (pids[i] <= 0 || (i && pids[i] == pids[i - 1])) continue;
        NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pids[i]];
        if (app) [apps addObject:app];
    }
    free(pids);
    return [apps copy];
}

@implementation MacWorkspace (RunningApplications)
static NSArray *applications;

- (void)darlingRefreshApplications:(NSTimer *)timer {
    NSArray *updated = snapshot();
    if (!updated || [updated isEqualToArray:self.runningApplications]) return;
    [self willChangeValueForKey:@"runningApplications"];
    @synchronized(self) {
        applications = updated;
    }
    [self didChangeValueForKey:@"runningApplications"];
}

- (NSArray *)runningApplications {
    // MacWorkspace is a singleton. Only replace its snapshot on the main
    // loop, keeping earlier copies usable by readers on other threads.
    @synchronized(self) {
        if (!applications) {
            applications = snapshot() ?: @[];
            NSTimer *timer = [NSTimer timerWithTimeInterval:0.4 target:self
                selector:@selector(darlingRefreshApplications:) userInfo:0 repeats:1];
            [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
        }
        return applications;
    }
}
@end

extern const void *LSCopyDefaultRoleHandlerForContentType(const void *, unsigned);
extern const void *LSCopyDefaultApplicationURLForContentType(const void *, unsigned, void *);

@implementation MacWorkspace (ContentTypes)
- (NSURL *)URLForApplicationToOpenContentType:(UTType *)type {
    NSString *identifier = type.identifier;
    if (!identifier) return 0;
    // The guest role handler checks user overrides before declared types.
    // A stale association can refer to an application no longer present.
    const void *uti = (__bridge const void *)identifier;
    NSString *handler = (__bridge_transfer NSString *)LSCopyDefaultRoleHandlerForContentType(uti, UINT_MAX);
    NSURL *url = handler ? [self URLForApplicationWithBundleIdentifier:handler] : 0;
    return url ?: (__bridge_transfer NSURL *)LSCopyDefaultApplicationURLForContentType(uti, UINT_MAX, 0);
}
@end
