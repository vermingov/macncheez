// SPDX-License-Identifier: GPL-3.0-or-later
#import "modules/Task.h"
extern int applyConstraint(NSTask *, const char *, int);
extern int printf(const char *, ...);
@interface NSString (Path)
+ (instancetype)stringWithUTF8String:(const char *)text;
@end
@interface NSTask (Execution)
- (void)setLaunchPath:(NSString *)path;
- (signed char)launchAndReturnError:(NSError **)error;
- (int)processIdentifier;
- (void)waitUntilExit;
- (int)terminationStatus;
@end

static int attempt(const char *path, const char *identity, int clear, int allow) {
    NSTask *task = [NSTask new];
    [task setLaunchPath:[NSString stringWithUTF8String:path]];
    int status = applyConstraint(task, identity, clear);
    if (status) return status;
    NSError *error = 0;
    int success = [task launchAndReturnError:&error];
    if (!allow) return !success && error ? 0 : 5;
    if (!success || error || [task processIdentifier] < 1) return 6;
    [task waitUntilExit];
    int result = [task terminationStatus];
    if (clear && result != 0) return 7;
    printf("Accepted %s task, child exit status %d\n", clear ? "unconstrained" : "signed", result);
    return 0;
}

int main(int argc, char **argv) {
    // The optional last argument permits a separate, controlled positive launch.
    if (argc != 4 && argc != 5) return 1;
    @autoreleasepool {
        int status = attempt(argv[1], "org.example.unrelated", 0, 0);
        if (!status) status = attempt(argv[2], argv[3], 0, 0);
        if (!status) status = attempt(argv[2], argv[3], 1, 1);
        if (!status && argc == 5) status = attempt(argv[1], argv[3], 0, 1);
        if (!status) printf("Task signature mismatches, unsigned rejection and clearing passed\n");
        return status;
    }
}
