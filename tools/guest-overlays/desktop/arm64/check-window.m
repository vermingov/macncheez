// SPDX-License-Identifier: GPL-3.0-or-later
// Link directly to the target frameworks. No host SDK is needed.
extern int puts(const char *), fflush(void *);
@interface NSObject
+ (instancetype)alloc;
@end
@interface NSString : NSObject
+ (instancetype)stringWithUTF8String:(const char *)bytes;
- (unsigned long)length;
@end
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
- (void)finishLaunching;
@end
typedef struct { double x, y, width, height; } WindowRect;
@interface NSWindow : NSObject
- (instancetype)initWithContentRect:(WindowRect)rect styleMask:(unsigned long)mask backing:(unsigned long)store defer:(_Bool)defer;
- (void)setTitle:(NSString *)title;
- (void)makeKeyAndOrderFront:(id)sender;
- (_Bool)isVisible;
@end
@interface NSDate : NSObject
+ (instancetype)dateWithTimeIntervalSinceNow:(double)interval;
@end
@interface NSRunLoop : NSObject
+ (instancetype)currentRunLoop;
- (void)runUntilDate:(NSDate *)date;
@end
static void report(const char *step) { puts(step); fflush(0); }
int main(int argc, char **argv) {
    @autoreleasepool {
        report("START guest");
        NSString *title = [NSString stringWithUTF8String:"MacnCheez"];
        if ([title length] != 9) return 1;
        report("PASS Foundation");
        if (argc > 1) return 0;
        NSApplication *app = [NSApplication sharedApplication];
        if (!app) return 2;
        report("PASS NSApplication");
        NSWindow *window = [[NSWindow alloc] initWithContentRect:(WindowRect){100,100,480,320}
                                                       styleMask:9 backing:2 defer:0];
        if (!window) return 3;
        report("PASS NSWindow");
        [window setTitle:title];
        report("PASS window title");
        [app finishLaunching];
        report("PASS application launch");
        [window makeKeyAndOrderFront:0];
        report("PASS order front");
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:4]];
        if (![window isVisible]) return 4;
        report("PASS visible");
        return 0;
    }
}
