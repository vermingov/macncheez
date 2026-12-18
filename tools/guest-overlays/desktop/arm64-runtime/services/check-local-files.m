// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <unistd.h>
#include <dispatch/dispatch.h>

@interface RejectFile : NSObject <NSURLSessionDataDelegate> {
  @public
    dispatch_semaphore_t finished;
    BOOL gotResponse, gotData, cancelled;
}
@end

@implementation RejectFile
- (void)URLSession:(NSURLSession *)session
              dataTask:(NSURLSessionDataTask *)task
    didReceiveResponse:(NSURLResponse *)response
     completionHandler:(void (^)(NSURLSessionResponseDisposition))decision {
    gotResponse = YES;
    decision(NSURLSessionResponseCancel);
}
- (void)URLSession:(NSURLSession *)session
          dataTask:(NSURLSessionDataTask *)task
    didReceiveData:(NSData *)data {
    gotData = YES;
}
- (void)URLSession:(NSURLSession *)session
                    task:(NSURLSessionTask *)task
    didCompleteWithError:(NSError *)error {
    cancelled = error.code == NSURLErrorCancelled;
    dispatch_semaphore_signal(finished);
}
@end

static BOOL rejectFile(NSURL *url) {
    RejectFile *delegate = [RejectFile new];
    delegate->finished = dispatch_semaphore_create(0);
    NSURLSession *session =
        [NSURLSession sessionWithConfiguration:[NSURLSessionConfiguration ephemeralSessionConfiguration]
                                      delegate:delegate
                                 delegateQueue:nil];
    [[session dataTaskWithURL:url] resume];
    BOOL completed =
        !dispatch_semaphore_wait(delegate->finished, dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC));
    [session finishTasksAndInvalidate];
    return completed && delegate->gotResponse && !delegate->gotData && delegate->cancelled;
}

static int load(NSURL *url, NSInteger code, NSData *expected) {
    dispatch_semaphore_t finished = dispatch_semaphore_create(0);
    __block BOOL ok = NO;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession]
          dataTaskWithURL:url
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            if (code)
                ok = [error.domain isEqual:NSURLErrorDomain] && error.code == code && !data;
            else
                ok = !error && [data isEqual:expected] && [response.MIMEType isEqual:@"text/html"] &&
                     response.expectedContentLength == (long long)expected.length;
            dispatch_semaphore_signal(finished);
        }];
    [task resume];
    return !dispatch_semaphore_wait(finished, dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC)) && ok;
}

int main(void) {
    @autoreleasepool {
        NSURL *url = [NSURL
            fileURLWithPath:[NSTemporaryDirectory()
                                stringByAppendingPathComponent:[NSString
                                                                   stringWithFormat:@"local files-%d.html",
                                                                                    getpid()]]];
        NSData *bytes = [NSMutableData dataWithLength:70001];
        if (![bytes writeToURL:url atomically:YES])
            return 1;
        BOOL ok = load(url, 0, bytes) && rejectFile(url);
        [[NSFileManager defaultManager] removeItemAtURL:url error:NULL];
        if (!ok)
            return 2;
        if (!load(url, NSURLErrorFileDoesNotExist, nil))
            return 3;
        if (!load([url URLByDeletingLastPathComponent], NSURLErrorFileIsDirectory, nil))
            return 4;
        if (!load([NSURL URLWithString:@"file://example.invalid/tmp/test.html"], NSURLErrorUnsupportedURL,
                  nil))
            return 5;
        if (!load([NSURL URLWithString:@"unknown://example.invalid/"], NSURLErrorUnsupportedURL, nil))
            return 6;
        puts("PASS URLSession local file data, MIME type, delegate cancellation and invalid requests");
    }
    return 0;
}
