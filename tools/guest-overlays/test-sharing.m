// SPDX-License-Identifier: GPL-3.0-or-later
#import "SharingPicker.h"
extern int puts(const char *);
extern NSString *NSModalPanelRunLoopMode;
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
- (void)abortModal;
- (id)modalWindow;
@end
@interface NSError (Code)
- (long)code;
@end
@interface NSDate : NSObject
+ (instancetype)dateWithTimeIntervalSinceNow:(double)seconds;
@end
@interface NSTimer : NSObject
+ (instancetype)timerWithTimeInterval:(double)interval target:(id)target selector:(SEL)action
                             userInfo:(id)info repeats:(BOOL)repeats;
- (void)invalidate;
@end
@interface NSRunLoop : NSObject
+ (instancetype)currentRunLoop;
- (void)runUntilDate:(NSDate *)date;
- (void)addTimer:(NSTimer *)timer forMode:(NSString *)mode;
@end
@interface Watch : NSObject <SCContentSharingPickerObserver>
@property int cancelled, failed, updated, panels;
@end
@implementation Watch
- (void)contentSharingPicker:(SCContentSharingPicker *)picker didCancelForStream:(SCStream *)stream {
    self.cancelled++;
}
- (void)contentSharingPicker:(SCContentSharingPicker *)picker didUpdateWithFilter:(SCContentFilter *)filter forStream:(SCStream *)stream {
    self.updated++;
}
- (void)contentSharingPickerStartDidFailWithError:(NSError *)error {
    if (error.code == -3812) self.failed++;
}
- (void)closePanel:(NSTimer *)timer {
    NSApplication *app = [NSApplication sharedApplication];
    if (app.modalWindow) {
        self.panels++;
        [app abortModal];
    }
}
@end
static void pump(double seconds) {
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
}
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        SCContentSharingPicker *picker = [SCContentSharingPicker sharedPicker];
        if (picker != [SCContentSharingPicker sharedPicker] || picker.active) return 1;
        Watch *watch = [Watch new];
        [picker addObserver:watch];
        [picker addObserver:watch];
        [picker present];
        pump(.15);
        if (watch.failed != 1) return 2;
        picker.active = 1;
        SCContentSharingPickerConfiguration *config = [SCContentSharingPickerConfiguration new];
        config.allowedPickerModes = 1;
        picker.defaultConfiguration = config;
        config.allowedPickerModes = 16;
        if (picker.defaultConfiguration.allowedPickerModes != 1) return 3;
        [picker present];
        pump(.15);
        if (watch.failed != 2) return 4;
        picker.defaultConfiguration = config;
        [picker presentPickerUsingContentStyle:1];
        pump(.15);
        if (watch.failed != 3) return 5;
        config.excludedBundleIDs = @[@"org.example.hidden"];
        picker.defaultConfiguration = config;
        [picker present];
        pump(.15);
        if (watch.failed != 4) return 6;
        config.excludedBundleIDs = @[];
        picker.defaultConfiguration = config;
        [picker present];
        picker.active = 0;
        picker.active = 1;
        pump(.15);
        if (watch.failed != 5 || watch.updated || watch.cancelled) return 9;
        NSTimer *timer = [NSTimer timerWithTimeInterval:.2 target:watch selector:@selector(closePanel:) userInfo:0 repeats:1];
        [[NSRunLoop currentRunLoop] addTimer:timer forMode:NSModalPanelRunLoopMode];
        [picker presentPickerUsingContentStyle:2];
        pump(1.5);
        [timer invalidate];
        if (!watch.panels || watch.cancelled != 1 || watch.updated || watch.failed != 5) return 7;
        [picker removeObserver:watch];
        picker.active = 0;
        [picker present];
        pump(.15);
        if (watch.failed != 5 || watch.updated) return 8;
        puts("Sharing picker rejected unsupported scopes, presented and cancelled without returning a filter");
    }
}
