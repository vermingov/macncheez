// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdatomic.h>
@interface NSWorkspaceOpenConfiguration : NSObject
+ (instancetype)configuration;
@end
@interface NSRunningApplication : NSObject
@property(readonly) int processIdentifier;
@end
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
@end
@interface NSWorkspace : NSObject
+ (instancetype)sharedWorkspace;
- (NSURL *)URLForApplicationWithBundleIdentifier:(NSString *)identifier;
- (void)openApplicationAtURL:(NSURL *)url configuration:(NSWorkspaceOpenConfiguration *)config
           completionHandler:(void (^)(NSRunningApplication *, NSError *))handler;
@end

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSWorkspace *workspace = [NSWorkspace sharedWorkspace];
        NSURL *url = [workspace URLForApplicationWithBundleIdentifier:@"com.apple.TextEdit"];
        if (![url.path isEqualToString:@"/Applications/TextEdit.app"]) {
            puts("FAIL TextEdit lookup");
            return 1;
        }
        puts("PASS TextEdit lookup");
        fflush(stdout);
        static _Atomic int result;
        [workspace openApplicationAtURL:url configuration:[NSWorkspaceOpenConfiguration configuration]
            completionHandler:^(NSRunningApplication *app, NSError *error) {
                if (error) fprintf(stderr, "launch error %ld\n", (long)error.code);
                result = (!error && app.processIdentifier > 0) ? 1 : -1;
            }];
        for (int i = 0; i < 250 && !result; ++i)
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        if (result != 1) return 2;
        puts("PASS TextEdit launch");
        return 0;
    }
}
