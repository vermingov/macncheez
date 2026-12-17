// SPDX-License-Identifier: GPL-3.0-or-later
// Set or read Launch Services defaults in the calling guest profile only.
#import <Foundation/Foundation.h>
#import <CoreServices/CoreServices.h>
#include <stdio.h>
#include <string.h>

static NSString *handler(NSString *scheme) {
    return [(NSString *)LSCopyDefaultHandlerForURLScheme((CFStringRef)scheme) autorelease];
}

static BOOL matches(NSString *actual, NSString *expected) {
    return actual && [actual caseInsensitiveCompare:expected] == NSOrderedSame;
}

static BOOL supportsWeb(NSDictionary *info) {
    id types = [info objectForKey:@"CFBundleURLTypes"];
    if (![types isKindOfClass:[NSArray class]]) return NO;
    BOOL http = NO, https = NO;
    for (id type in types) {
        if (![type isKindOfClass:[NSDictionary class]]) continue;
        id schemes = [type objectForKey:@"CFBundleURLSchemes"];
        if (![schemes isKindOfClass:[NSArray class]]) continue;
        for (id scheme in schemes) {
            if (![scheme isKindOfClass:[NSString class]]) continue;
            http |= matches(scheme, @"http");
            https |= matches(scheme, @"https");
        }
    }
    return http && https;
}

static NSString *browserID(NSString *path) {
    if (![path isAbsolutePath] || !matches([path pathExtension], @"app")) return nil;
    NSBundle *bundle = [NSBundle bundleWithPath:path];
    NSDictionary *info = [bundle infoDictionary];
    NSString *identifier = [bundle bundleIdentifier];
    if (![[info objectForKey:@"CFBundlePackageType"] isEqual:@"APPL"] ||
        ![identifier isKindOfClass:[NSString class]] || ![identifier length] ||
        [identifier rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]].location != NSNotFound ||
        ![bundle executablePath] ||
        ![[NSFileManager defaultManager] isExecutableFileAtPath:[bundle executablePath]] ||
        !supportsWeb(info)) return nil;
    return identifier;
}

static BOOL setHandler(NSString *scheme, NSString *identifier) {
    OSStatus status = LSSetDefaultHandlerForURLScheme((CFStringRef)scheme, (CFStringRef)identifier);
    if (status == noErr && matches(handler(scheme), identifier)) return YES;
    fprintf(stderr, "Cannot verify %s handler (OSStatus %d)\n", [scheme UTF8String], (int)status);
    return NO;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc == 2 && !strcmp(argv[1], "--get")) {
            for (NSString *scheme in @[@"http", @"https"])
                printf("%s=%s\n", [scheme UTF8String], [handler(scheme) UTF8String] ?: "");
            return 0;
        }
        if (argc != 3 || (strcmp(argv[1], "--set") && strcmp(argv[1], "--check"))) {
            fputs("Usage: Browser --get | --check /path/Browser.app | --set /path/Browser.app\n", stderr);
            return 2;
        }
        NSString *path = [NSString stringWithUTF8String:argv[2]];
        NSString *identifier = browserID(path);
        if (!identifier) {
            fputs("Choose an executable Mac app declaring both HTTP and HTTPS.\n", stderr);
            return 2;
        }
        NSString *http = handler(@"http"), *https = handler(@"https");
        if (!strcmp(argv[1], "--check"))
            return matches(http, identifier) && matches(https, identifier) ? 0 : 1;

        OSStatus status = LSRegisterURL((CFURLRef)[NSURL fileURLWithPath:path isDirectory:YES], true);
        if (status != noErr) {
            fprintf(stderr, "Launch Services registration failed (OSStatus %d)\n", (int)status);
            return 1;
        }
        if (setHandler(@"http", identifier) && setHandler(@"https", identifier)) return 0;
        // Restore existing preferences on partial failure. The public setter
        // does not provide a way to restore an absent handler.
        if (http && matches(handler(@"http"), identifier)) setHandler(@"http", http);
        if (https && matches(handler(@"https"), identifier)) setHandler(@"https", https);
        return 1;
    }
}
