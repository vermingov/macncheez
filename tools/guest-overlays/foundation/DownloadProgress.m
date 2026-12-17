// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>

// Sample only tasks whose progress was requested. Keep the existing delegate
// and body callbacks intact. No timer owns the task or keeps it alive.
static void sampleDownload(NSURLSessionDownloadTask *task, NSProgress *progress) {
    NSURLSessionTaskState state = task.state;
    int64_t received = task.countOfBytesReceived;
    int64_t total = task.countOfBytesExpectedToReceive;
    if (state == NSURLSessionTaskStateCompleted && !task.error) {
        total = received = received > 0 ? received : 1;
    } else if (total <= 0) {
        total = -1;
    }
    if (progress.totalUnitCount != total) progress.totalUnitCount = total;
    if (progress.completedUnitCount != received) progress.completedUnitCount = received;
    if (state == NSURLSessionTaskStateCompleted || state == NSURLSessionTaskStateCanceling ||
        progress.cancelled) return;

    __weak NSURLSessionDownloadTask *weakTask = task;
    int64_t delay = state == NSURLSessionTaskStateSuspended ? 250 : 100;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay * NSEC_PER_MSEC),
                   dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        @autoreleasepool {
            NSURLSessionDownloadTask *live = weakTask;
            if (live) sampleDownload(live, progress);
        }
    });
}

@implementation NSURLSessionDownloadTask (DownloadProgress)
- (NSProgress *)progress {
    static char key;
    @synchronized(self) {
        NSProgress *progress = objc_getAssociatedObject(self, &key);
        if (!progress) {
            progress = [NSProgress discreteProgressWithTotalUnitCount:-1];
            __weak NSURLSessionDownloadTask *task = self;
            progress.cancellable = YES;
            progress.pausable = YES;
            progress.cancellationHandler = ^{ [task cancel]; };
            progress.pausingHandler = ^{ [task suspend]; };
            progress.resumingHandler = ^{ [task resume]; };
            objc_setAssociatedObject(self, &key, progress, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            sampleDownload(self, progress);
        }
        return progress;
    }
}
@end
