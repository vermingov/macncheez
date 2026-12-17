// SPDX-License-Identifier: GPL-3.0-or-later
// Compiled only by check-browser, in a disposable profile with synthetic apps.
#import <AppKit/AppKit.h>
#import <CoreServices/CoreServices.h>
#include <dispatch/dispatch.h>
#include <stdio.h>
#include <stdlib.h>

#define CHECK(test) do { if (!(test)) { fprintf(stderr, "Browser check failed at %d\n", __LINE__); return 1; } } while (0)

int main(void) {
    @autoreleasepool {
        NSWorkspace *workspace = [NSWorkspace sharedWorkspace];
        NSURL *url = [NSURL URLWithString:@"https://example.invalid/simple"];
        NSString *path = [NSString stringWithUTF8String:getenv("MACNCHEEZ_WEB_BUNDLE")];
        NSURL *browser = [NSURL fileURLWithPath:path isDirectory:YES];
        NSString *identifier = @"org.macncheez.test.desktop";
        for (NSString *scheme in @[@"http", @"HTTPS"]) {
            CFStringRef actual = LSCopyDefaultHandlerForURLScheme((CFStringRef)scheme);
            CHECK(actual && CFEqual(actual, (CFStringRef)identifier));
            CFRelease(actual);
        }
        CHECK([[workspace URLForApplicationToOpenURL:url] isEqual:browser]);
        NSURL *resolved = [workspace URLForApplicationWithBundleIdentifier:identifier];
        CHECK([resolved isEqual:browser]);
        CHECK([[workspace URLsForApplicationsToOpenURL:url] containsObject:browser]);
        CFURLRef app = NULL;
        CHECK(!LSGetApplicationForURL((CFURLRef)url, kLSRolesAll, NULL, &app));
        CHECK(app && CFEqual(app, (CFURLRef)browser));
        CFRelease(app);

        CHECK([workspace openURL:url]);
        NSError *error = nil;
        [workspace openURL:[NSURL URLWithString:@"https://example.invalid/options"]
                   options:NSWorkspaceLaunchWithoutAddingToRecents configuration:@{} error:&error];
        CHECK(!error);
        dispatch_semaphore_t done = dispatch_semaphore_create(0);
        __block BOOL ok = NO;
        [workspace openURL:[NSURL URLWithString:@"http://example.invalid/async"]
             configuration:[NSWorkspaceOpenConfiguration configuration]
         completionHandler:^(NSRunningApplication *app, NSError *failure) {
            ok = failure == nil;
            dispatch_semaphore_signal(done);
        }];
        CHECK(dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC)) == 0);
        dispatch_release(done);
        CHECK(ok);

        // Some callers resolve the scheme handler first, then target that exact app.
        [workspace openURLs:@[[NSURL URLWithString:@"https://example.invalid/selected"]]
            withApplicationAtURL:resolved options:0 configuration:@{} error:&error];
        CHECK(!error);
        CHECK([workspace openURLs:@[[NSURL URLWithString:@"https://example.invalid/by-id"]]
            withAppBundleIdentifier:identifier options:0
            additionalEventParamDescriptor:nil launchIdentifiers:NULL]);

        // A missing explicitly requested application must not become a web request.
        LSLaunchURLSpec spec = {
            .appURL = (CFURLRef)[NSURL fileURLWithPath:@"/Applications/Missing.app" isDirectory:YES],
            .itemURLs = (CFArrayRef)@[url],
        };
        CHECK(LSOpenFromURLSpec(&spec, NULL) != 0);
        CHECK(![workspace URLForApplicationToOpenURL:[NSURL URLWithString:@"mc-test-missing://none"]]);
        // The prefix still owns applications other than the desktop browser.
        CHECK([workspace URLForApplicationWithBundleIdentifier:@"org.macncheez.test.second"]);
    }
    return 0;
}
