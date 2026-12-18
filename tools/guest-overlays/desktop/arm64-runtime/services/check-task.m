// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <dispatch/dispatch.h>

int main(void) {
    @autoreleasepool {
        NSTask *task = [[NSTask alloc] init];
        task.currentDirectoryURL = [NSURL fileURLWithPath:@"/" isDirectory:YES];
        if (![task.currentDirectoryURL.path isEqual:@"/"]) return 1;
        task.currentDirectoryURL = nil;
        if (task.currentDirectoryURL != nil) return 2;
        fprintf(stderr, "PASS reset current directory URL\n");
        task.executableURL = [NSURL fileURLWithPath:@"/bin/pwd"];
        NSPipe *pipe = [NSPipe pipe];
        task.standardOutput = pipe;
        NSError *error = nil;
        if (![task launchAndReturnError:&error]) {
            fprintf(stderr, "pwd launch error %ld\n", (long)error.code);
            return 3;
        }
        NSData *bytes = [[pipe fileHandleForReading] readDataToEndOfFile];
        [task waitUntilExit];
        NSString *result = [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding];
        NSString *expected = [[[NSFileManager defaultManager] currentDirectoryPath] stringByAppendingString:@"\n"];
        if (task.terminationStatus || ![result isEqual:expected]) return 4;
        fprintf(stderr, "PASS child inherited current directory\n");
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        __block int status = -1;
        NSTask *child = [[NSTask alloc] init];
        child.executableURL = [NSURL fileURLWithPath:@"/bin/sh"];
        child.arguments = @[@"-c", @"exit 17"];
        child.terminationHandler = ^(NSTask *finished) {
            if (finished.terminationReason == NSTaskTerminationReasonExit)
                status = finished.terminationStatus;
            dispatch_semaphore_signal(done);
        };
        if (![child launchAndReturnError:&error]) return 5;
        [child waitUntilExit];
        if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC))) return 6;
        if (status != 17 || child.terminationStatus != status || child.running) return 7;
        fprintf(stderr, "PASS short-lived child reported exit 17 to waiter and handler\n");
        return 0;
    }
}
