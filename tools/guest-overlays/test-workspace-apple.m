// SPDX-License-Identifier: GPL-3.0-or-later
#import "WorkspaceOpen.h"
extern const char *getenv(const char *);
extern int strcmp(const char *, const char *);
extern int getpid(void), printf(const char *, ...), usleep(unsigned), fflush(void *);
extern int CFRunLoopRunInMode(const void *, double, unsigned char);
extern const void *const kCFRunLoopDefaultMode;
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
@end
@interface NSString (Creation)
+ (instancetype)stringWithUTF8String:(const char *)bytes;
@end
@interface NSAppleEventDescriptor (Payload)
+ (instancetype)appleEventWithEventClass:(unsigned)cls eventID:(unsigned)eid
                        targetDescriptor:(NSAppleEventDescriptor *)target returnID:(short)rid transactionID:(int)tid;
+ (instancetype)descriptorWithBundleIdentifier:(NSString *)identifier;
+ (instancetype)descriptorWithInt32:(int)value;
- (void)setParamDescriptor:(NSAppleEventDescriptor *)value forKeyword:(unsigned)key;
- (NSAppleEventDescriptor *)paramDescriptorForKeyword:(unsigned)key;
- (int)int32Value;
@end
@interface NSAppleEventManager : NSObject
+ (instancetype)sharedAppleEventManager;
- (void)setEventHandler:(id)handler andSelector:(SEL)action forEventClass:(unsigned)cls andEventID:(unsigned)eid;
@end
@interface Receiver : NSObject
@property int count;
@end
@implementation Receiver
- (void)receive:(NSAppleEventDescriptor *)request reply:(NSAppleEventDescriptor *)response {
    int value = [request paramDescriptorForKeyword:'----'].int32Value;
    if (value != 121 + self.count) self.count = -100;
    else self.count++;
}
@end

static int receive(void) {
    Receiver *receiver = [Receiver new];
    [[NSAppleEventManager sharedAppleEventManager] setEventHandler:receiver andSelector:@selector(receive:reply:)
                                                   forEventClass:'TstA' andEventID:'Send'];
    for (int i = 0; i < 160 && receiver.count < 2; ++i)
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, 0);
    printf("Receiver %d accepted %d test events\n", getpid(), receiver.count);
    fflush(0);
    return receiver.count == 2 ? 0 : 1;
}
static int send(NSURL *url, int number) {
    NSAppleEventDescriptor *target = [NSAppleEventDescriptor descriptorWithBundleIdentifier:@"org.example.EventTest"];
    NSAppleEventDescriptor *event = [NSAppleEventDescriptor appleEventWithEventClass:'TstA' eventID:'Send'
                                              targetDescriptor:target returnID:-1 transactionID:0];
    if (!target || !event) return 0;
    [event setParamDescriptor:[NSAppleEventDescriptor descriptorWithInt32:number] forKeyword:'----'];
    NSWorkspaceOpenConfiguration *config = [NSWorkspaceOpenConfiguration configuration];
    config.appleEvent = event;
    config.arguments = @[@"check-argument"];
    config.environment = [NSDictionary dictionaryWithObject:@"visible" forKey:@"TEST_APPLE_EVENT"];
    __block _Atomic int done = 0;
    __block int pid = 0;
    [[NSWorkspace sharedWorkspace] openApplicationAtURL:url configuration:config
        completionHandler:^(NSRunningApplication *app, NSError *error) {
            if (!error) pid = app.processIdentifier;
            done = 1;
        }];
    for (int i = 0; i < 130 && !done; ++i) usleep(50000);
    return done ? pid : 0;
}
int main(int argc, char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        if (argc == 1) return 5;
        if (!strcmp(argv[1], "check-argument")) {
            const char *value = getenv("TEST_APPLE_EVENT");
            if (argc != 2 || !value || strcmp(value, "visible")) return 6;
            return receive();
        }
        NSURL *missing = [NSURL fileURLWithPath:@"/does-not-exist/Absent.app" isDirectory:1];
        if (send(missing, 121)) return 7;
        NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]] isDirectory:1];
        int pid = send(url, 121);
        if (!pid) return 2;
        usleep(350000);
        if (send(url, 122) != pid) return 3;
        printf("Sent both test events to %d\n", pid);
        fflush(0);
        for (int i = 0; i < 100; ++i) {
            if (![NSRunningApplication runningApplicationWithProcessIdentifier:pid]) return 0;
            usleep(100000);
        }
        return 4;
    }
}
