// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>

@interface NSPopover : NSObject @end
@interface NSTextContainer : NSObject
- (id)initWithContainerSize:(NSSize)size;
@property(nonatomic) NSUInteger lineBreakMode;
@end
@interface NSURLSessionDownloadTask (Progress)
- (NSProgress *)progress;
@end
extern NSString *const AVFileTypeAppleM4V, *const CNContactIdentifierKey;
extern NSString *const kCIContextPriorityRequestLow, *const EKEventStoreChangedNotification;
extern NSString *const kMDQueryScopeComputer;
extern int checkTransform(NSString *);

static BOOL checkPopoverKey(void) {
    // Quirk: setting the arrow preference must not suppress unrelated errors.
    NSPopover *p = [NSPopover new], *q = [NSPopover new];
    [p setValue:@YES forKey:@"shouldHideAnchor"];
    if (![[p valueForKey:@"shouldHideAnchor"] boolValue] || [[q valueForKey:@"shouldHideAnchor"] boolValue]) return NO;
    @try {
        [p setValue:@YES forKey:@"nonexistentTestKey"];
    } @catch (NSException *ex) {
        return [ex.name isEqualToString:NSUndefinedKeyException];
    }
    return NO;
}
int main(void) {
    @autoreleasepool {
        if (![AVFileTypeAppleM4V isEqualToString:@"com.apple.m4v-video"] ||
            ![CNContactIdentifierKey isEqualToString:@"identifier"] ||
            ![kCIContextPriorityRequestLow length] || ![EKEventStoreChangedNotification length] ||
            ![kMDQueryScopeComputer isEqualToString:NSMetadataQueryLocalComputerScope]) return 1;
        if (!checkPopoverKey()) return 2;
        NSTextContainer *box = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(200, 80)];
        if (box.lineBreakMode != 0) return 3;
        box.lineBreakMode = 4;
        if (box.lineBreakMode != 4) return 4;
        if (checkTransform(NSStringTransformStripDiacritics)) return 5;
        NSURLSession *session = [NSURLSession sharedSession];
        NSURLSessionDownloadTask *task = [session downloadTaskWithURL:[NSURL URLWithString:@"http://127.0.0.1:1/"]];
        NSProgress *progress = [task progress];
        if (!progress || progress != [task progress] || !progress.cancellable || progress.completedUnitCount != 0) return 6;
        [progress cancel];
        for (int i = 0; i < 50 && task.state == NSURLSessionTaskStateSuspended; i++) usleep(10000);
        if (!progress.cancelled || task.state == NSURLSessionTaskStateSuspended) return 7;
        puts("Guest framework extensions passed");
    }
    return 0;
}
