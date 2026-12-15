// SPDX-License-Identifier: GPL-3.0-or-later
#import "WorkspaceOpen.h"

extern NSString *const NSOSStatusErrorDomain;
extern int usleep(unsigned);
extern void *dispatch_get_global_queue(long, unsigned long);
extern void dispatch_async(void *, void (^)(void));

// ABI of the pinned Darling CoreServices FileManager.h and LSOpenDeprecated.h.
typedef struct { unsigned char opaque[80]; } FSRef;
typedef struct { unsigned high, low; } ProcessSerialNumber;
#pragma pack(push, 2)
typedef struct {
    long version;
    unsigned flags;
    const FSRef *application;
    void *context;
    const void *environment;
    const void *argv;
    const void *initialEvent;
} LaunchParameters;
#pragma pack(pop)
_Static_assert(sizeof(LaunchParameters) == 52, "LSApplicationParameters ABI");
extern unsigned char CFURLGetFSRef(const void *, FSRef *);
extern int LSOpenApplication(const LaunchParameters *, ProcessSerialNumber *);

@interface MacWorkspace : NSWorkspace
@end
@interface NSBundle : NSObject
+ (instancetype)bundleWithURL:(NSURL *)url;
- (NSString *)executablePath;
@end
@interface NSArray (Append)
- (NSArray *)arrayByAddingObjectsFromArray:(NSArray *)array;
@end

static int launch(NSURL *url, unsigned flags, NSArray *args, NSDictionary *environment,
                  NSAppleEventDescriptor *event, ProcessSerialNumber *psn) {
    FSRef ref;
    if (!url || !event.aeDesc) return -50;
    if (!CFURLGetFSRef((__bridge const void *)url.absoluteURL, &ref)) return -43;
    // LSOpenApplication takes the entire argv vector. NSWorkspace supplies
    // only the arguments following the executable's path.
    NSArray *argv = 0;
    if (args.count) {
        NSString *executable = [NSBundle bundleWithURL:url].executablePath;
        if (!executable) return -43;
        argv = [@[executable] arrayByAddingObjectsFromArray:args];
    }
    LaunchParameters params = {
        .application = &ref,
        .flags = flags,
        .environment = (__bridge const void *)environment,
        .argv = (__bridge const void *)argv,
        .initialEvent = event.aeDesc,
    };
    return LSOpenApplication(&params, psn);
}

extern const char *getenv(const char *);
@interface NSString (Desktop)
+ (instancetype)stringWithUTF8String:(const char *)bytes;
- (signed char)isEqualToString:(NSString *)other;
- (NSString *)stringByStandardizingPath;
@end
@interface NSURL (Desktop)
- (NSString *)path;
@end
@interface NSMutableDictionary : NSDictionary
+ (instancetype)dictionary;
- (void)setObject:(id)value forKey:(id)key;
@end
@interface NSDictionary (Desktop)
- (NSMutableDictionary *)mutableCopy;
@end
@interface NSWorkspaceOpenConfiguration (Desktop)
- (instancetype)copy;
@end

// Launch Services creates the new process independently of this caller.
// Pass the private endpoint only to an explicitly selected bundle.
static NSWorkspaceOpenConfiguration *desktopConfiguration(NSURL *url, NSWorkspaceOpenConfiguration *config) {
    const char *bundle = getenv("DARLING_WORKSPACE_BUNDLE");
    const char *endpoint = getenv("DARLING_WORKSPACE_DESKTOP");
    if (!bundle || !*bundle || !endpoint || !*endpoint) return config;
    NSString *expected = [NSString stringWithUTF8String:bundle];
    if (![url.absoluteURL.path.stringByStandardizingPath isEqualToString:expected.stringByStandardizingPath])
        return config;
    NSString *path = [NSString stringWithUTF8String:endpoint];
    if (!path) return config;
    NSWorkspaceOpenConfiguration *copy = [config copy] ?: [NSWorkspaceOpenConfiguration configuration];
    NSMutableDictionary *environment = [config.environment mutableCopy] ?: [NSMutableDictionary dictionary];
    [environment setObject:path forKey:@"DARLING_CHILD_DESKTOP"];
    copy.environment = environment;
    return copy;
}

@implementation MacWorkspace (InitialEvent)
- (void)openApplicationAtURL:(NSURL *)url configuration:(NSWorkspaceOpenConfiguration *)config
           completionHandler:(WorkspaceHandler)handler {
    config = desktopConfiguration(url, config);
    NSAppleEventDescriptor *event = config.appleEvent;
    if (!event) {
        [self openURLs:0 withApplicationAtURL:url configuration:config completionHandler:handler];
        return;
    }
    unsigned flags = [config _launchFlags];
    NSArray *arguments = config.arguments;
    NSDictionary *environment = config.environment;
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        @autoreleasepool {
            ProcessSerialNumber psn = {0};
            int status = launch(url, flags, arguments, environment, event, &psn);
            if (!handler) return;
            NSRunningApplication *running = 0;
            if (!status && psn.low) {
                // Use the returned process, including when a second instance
                // of the same bundle was requested.
                for (int i = 0; i < 50 && !running; ++i) {
                    running = [NSRunningApplication runningApplicationWithProcessIdentifier:(int)psn.low];
                    if (!running) usleep(100000);
                }
            }
            NSError *error = status ? [NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:0] : 0;
            handler(running, error);
        }
    });
}
@end
