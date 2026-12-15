// SPDX-License-Identifier: GPL-3.0-or-later
#import "../WorkspaceOpen.h"

extern int testAccessibility(int, char **);
extern const char *getenv(const char *);
extern int strcmp(const char *, const char *), usleep(unsigned), access(const char *, int);
extern int open(const char *, int, ...), close(int);
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
@end
@interface NSString (Creation)
+ (instancetype)stringWithUTF8String:(const char *)bytes;
@end

// The parent and child share only the fresh test prefix's temporary directory.
static const char result[] = "/tmp/test-ax-success";
static int launch(const char *pid) {
    NSURL *url = [NSURL fileURLWithPath:@"/Volumes/SystemRoot/compat/TestAX.app" isDirectory:1];
    NSWorkspaceOpenConfiguration *config = [NSWorkspaceOpenConfiguration configuration];
    config.arguments = @[@"--child", [NSString stringWithUTF8String:pid]];
    config.environment = [NSDictionary dictionaryWithObject:@"kept" forKey:@"TEST_AX_ENV"];
    __block _Atomic int started = 0;
    [[NSWorkspace sharedWorkspace] openApplicationAtURL:url configuration:config
        completionHandler:^(NSRunningApplication *app, NSError *error) {
            started = app && !error ? 1 : -1;
        }];
    if ([config.environment objectForKey:@"DARLING_CHILD_DESKTOP"]) return 2;
    for (int i = 0; i < 250 && started >= 0; ++i) {
        if (started && !access(result, 0)) return 0;
        usleep(50000);
    }
    return 3;
}

int main(int argc, char **argv) {
    if (argc != 3) return testAccessibility(argc, argv);
    @autoreleasepool {
        [NSApplication sharedApplication];
        if (!strcmp(argv[1], "--workspace")) return launch(argv[2]);
        const char *setting = getenv("TEST_AX_ENV");
        if (strcmp(argv[1], "--child") || !setting || strcmp(setting, "kept") ||
            getenv("DARLING_CHILD_DESKTOP") || testAccessibility(2, argv + 1)) return 4;
        enum { WriteOnly = 1, Create = 0x200, Exclusive = 0x800 };
        int fd = open(result, WriteOnly | Create | Exclusive, 0600);
        return fd < 0 || close(fd);
    }
}
