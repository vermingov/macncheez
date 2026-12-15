// SPDX-License-Identifier: GPL-3.0-or-later
#import "RunningApplications.h"

extern int puts(const char *), printf(const char *, ...);
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
- (void)finishLaunching;
@end
@interface NSString (Creation)
+ (instancetype)stringWithUTF8String:(const char *)bytes;
@end
@interface NSTask : NSObject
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
@interface NSNotification : NSObject
- (id)object;
- (NSDictionary *)userInfo;
@end
@interface NSNotificationCenter (Listen)
- (void)addObserver:(id)observer selector:(SEL)action name:(NSString *)name object:(id)sender;
- (void)removeObserver:(id)observer;
@end
@interface Events : NSObject
@property int pid, launches, exits;
@end
@implementation Events
- (signed char)matches:(NSNotification *)event {
    NSRunningApplication *app = [event.userInfo objectForKey:NSWorkspaceApplicationKey];
    return event.object == [NSWorkspace sharedWorkspace] && app.processIdentifier == self.pid;
}
- (void)started:(NSNotification *)event {
    if ([self matches:event]) self.launches++;
}
- (void)stopped:(NSNotification *)event {
    if ([self matches:event]) self.exits++;
}
@end

static void pump(double seconds) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc == 2) {
            [[NSApplication sharedApplication] finishLaunching];
            pump(1.6);
            return 0;
        }
        if (argc != 4) return 1;
        // A consumer of the workspace center need not query runningApplications.
        NSNotificationCenter *center = [NSWorkspace sharedWorkspace].notificationCenter;
        Events *events = [Events new];
        [center addObserver:events selector:@selector(started:) name:NSWorkspaceDidLaunchApplicationNotification object:0];
        [center addObserver:events selector:@selector(stopped:) name:NSWorkspaceDidTerminateApplicationNotification object:0];
        for (int i = 1; i < argc; ++i) {
            NSTask *task = [NSTask new];
            [task setLaunchPath:[NSString stringWithUTF8String:argv[i]]];
            [task setArguments:@[@"child"]];
            events.launches = events.exits = 0;
            if (![task launchAndReturnError:0]) return 2;
            events.pid = task.processIdentifier;
            pump(1.2);
            [task waitUntilExit];
            if (task.terminationStatus) return 3;
            pump(0.9);
            int expected = i == 1;
            printf("App %d expected %d launch and termination events, received %d and %d\n",
                   i, expected, events.launches, events.exits);
            if (events.launches != expected || events.exits != expected) return 4;
        }
        [center removeObserver:events];
        puts("AppKit workspace sent regular application events and excluded accessory and background apps");
    }
}
