// SPDX-License-Identifier: GPL-3.0-or-later
#import "RunningApplications.h"
extern int puts(const char *);
extern int getpid(void);
extern UTType *const UTTypeFolder;
@interface NSURL : NSObject
- (signed char)isFileURL;
@end
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
@end
@interface NSBundle : NSObject
+ (instancetype)mainBundle;
- (NSString *)executablePath;
@end
@interface NSFileHandle : NSObject
- (void)closeFile;
@end
@interface NSPipe : NSObject
+ (instancetype)pipe;
- (NSFileHandle *)fileHandleForWriting;
@end
extern long read(int, void *, unsigned long);
@interface NSTask : NSObject
- (void)setStandardInput:(id)input;
- (void)setLaunchPath:(NSString *)path;
- (void)setArguments:(NSArray *)args;
- (signed char)launchAndReturnError:(NSError **)error;
- (int)processIdentifier;
- (void)waitUntilExit;
- (int)terminationStatus;
@end
@interface NSDate : NSObject
+ (instancetype)dateWithTimeIntervalSinceNow:(double)seconds;
@end
@interface NSRunLoop : NSObject
+ (instancetype)currentRunLoop;
- (void)runUntilDate:(NSDate *)date;
@end
@interface NSWorkspace (Observation)
- (void)addObserver:(id)observer forKeyPath:(NSString *)key options:(unsigned long)options context:(void *)context;
- (void)removeObserver:(id)observer forKeyPath:(NSString *)key;
@end
@interface Updates : NSObject
@property int changes;
@end
@implementation Updates
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object change:(id)change context:(void *)context {
    self.changes++;
}
@end

static void pump(double seconds) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}
static int occurrences(NSArray *apps, int pid) {
    int count = 0;
    for (unsigned long i = 0; i < apps.count; i++) {
        NSRunningApplication *app = apps[i];
        if (app.processIdentifier == pid) ++count;
    }
    return count;
}
int main(int argc, char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        if (argc > 1) {
            // Keep the child alive until the workspace has observed it.
            // A fixed delay races the first snapshot on translated CPUs.
            char byte;
            return read(0, &byte, 1) == 0 ? 0 : 11;
        }
        NSWorkspace *workspace = [NSWorkspace sharedWorkspace];
        if ([workspace URLForApplicationToOpenContentType:0]) return 9;
        NSURL *folderApp = [workspace URLForApplicationToOpenContentType:UTTypeFolder];
        if (!UTTypeFolder || (folderApp && !folderApp.isFileURL)) return 10;
        if (folderApp) puts("AppKit resolved a folder handler through Launch Services");
        NSArray *before = workspace.runningApplications;
        if (occurrences(before, getpid()) != 1) return 1;
        if (![before isEqualToArray:workspace.runningApplications]) return 2;
        Updates *updates = [Updates new];
        [workspace addObserver:updates forKeyPath:@"runningApplications" options:0 context:0];
        NSTask *child = [NSTask new];
        NSPipe *gate = [NSPipe pipe];
        [child setStandardInput:gate];
        [child setLaunchPath:[[NSBundle mainBundle] executablePath]];
        [child setArguments:@[@"child"]];
        NSError *error = 0;
        if (![child launchAndReturnError:&error]) return 3;
        int pid = child.processIdentifier;
        if (occurrences(workspace.runningApplications, pid)) return 4;
        for (int i = 0; i < 150 && !occurrences(workspace.runningApplications, pid); ++i) pump(0.1);
        NSArray *during = workspace.runningApplications;
        if (occurrences(during, pid) != 1 || occurrences(before, pid) || updates.changes == 0) return 5;
        int changes = updates.changes;
        [gate.fileHandleForWriting closeFile];
        [child waitUntilExit];
        if (child.terminationStatus) return 6;
        for (int i = 0; i < 80 && occurrences(workspace.runningApplications, pid); ++i) pump(0.1);
        [workspace removeObserver:updates forKeyPath:@"runningApplications"];
        if (occurrences(workspace.runningApplications, pid) || updates.changes <= changes) return 7;
        if (occurrences(during, pid) != 1 || occurrences(workspace.runningApplications, getpid()) != 1) return 8;
        puts("AppKit running applications, stable snapshots and child launch and exit observations passed");
    }
    return 0;
}
