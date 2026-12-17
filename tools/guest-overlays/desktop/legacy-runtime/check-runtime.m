// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#include <dispatch/dispatch.h>
#include <stdio.h>
#include <stdlib.h>
extern void dispatch_queue_set_width(dispatch_queue_t, long);
static int changes;
@interface Watch : NSObject
@end
@implementation Watch
- (void)observeValueForKeyPath:(NSString *)k
                      ofObject:(id)o
                        change:(NSDictionary *)c
                       context:(void *)ctx {
    changes++;
}
@end
extern void *NSAllocateCollectable(NSUInteger, NSUInteger);
extern void *NSReallocateCollectable(void *, NSUInteger, NSUInteger);
int main(void) {
    unsigned char *p = NSAllocateCollectable(8, 0);
    if (!p || p[0] || p[7])
        return 1;
    p[7] = 15;
    p = NSReallocateCollectable(p, 32, 0);
    if (!p || p[7] != 15)
        return 2;
    free(p);
    @autoreleasepool {
        NSOperation *op = [[NSOperation alloc] init];
        Watch *watch = [Watch new];
        [op addObserver:watch forKeyPath:@"isCancelled" options:0 context:NULL];
        if (![op observationInfo])
            return 3;
        [op cancel];
        [op removeObserver:watch forKeyPath:@"isCancelled"];
        fprintf(stderr, "KVO %d\n", changes);
        [op willChangeValueForKey:@"isCancelled"];
        [op didChangeValueForKey:@"isCancelled"];
        if (changes != 1 || ![op observationInfo])
            return 4;
        [op release];
        [watch release];
        dispatch_queue_t q = dispatch_queue_create("test", NULL);
        __block int completed = 0, errors = 0;
        for (int i = 0; i < 100; i++)
            dispatch_async(q, ^{
              if (completed++ != i)
                  errors++;
            });
        dispatch_barrier_sync(q, ^{
                              });
        fprintf(stderr, "ordered %d errors %d\n", completed, errors);
        if (completed != 100 || errors)
            return 5;
        dispatch_queue_set_width(q, 2);
        dispatch_semaphore_t entered = dispatch_semaphore_create(0);
        dispatch_semaphore_t leave = dispatch_semaphore_create(0);
        for (int i = 0; i < 2; i++)
            dispatch_async(q, ^{
              dispatch_semaphore_signal(entered);
              dispatch_semaphore_wait(leave, DISPATCH_TIME_FOREVER);
            });
        for (int i = 0; i < 2; i++)
            if (dispatch_semaphore_wait(entered, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC)))
                return 6;
        for (int i = 0; i < 2; i++)
            dispatch_semaphore_signal(leave);
        dispatch_barrier_sync(q, ^{
                              });
        dispatch_release(entered);
        dispatch_release(leave);
        dispatch_release(q);
        fprintf(stderr, "width ok\n");
    }
    return 0;
}
