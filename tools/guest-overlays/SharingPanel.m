// SPDX-License-Identifier: GPL-3.0-or-later
#import "SharingPicker.h"
extern id NSApp;
@interface NSString (Format)
+ (instancetype)stringWithFormat:(NSString *)format, ...;
@end
@interface NSProcessInfo : NSObject
+ (instancetype)processInfo;
- (NSString *)processName;
@end
@interface NSAlert : NSObject
- (void)setMessageText:(NSString *)message;
- (void)setInformativeText:(NSString *)description;
- (id)addButtonWithTitle:(NSString *)title;
- (long)runModal;
@end
@interface DarlingDisplayPickerPanel : NSObject <DarlingDisplaySelection>
@end
@implementation DarlingDisplayPickerPanel
+ (long)chooseDisplay:(unsigned)display width:(long)width height:(long)height hasNext:(BOOL)next {
    if (!NSApp) return -1;
    NSAlert *alert = [NSAlert new];
    [alert setMessageText:[NSString stringWithFormat:@"Share the entire display with %@?",
        [NSProcessInfo processInfo].processName]];
    [alert setInformativeText:[NSString stringWithFormat:
        @"Display %u (%ld × %ld). Everything visible on this display may be shared, including notifications.",
        display, width, height]];
    [alert addButtonWithTitle:@"Cancel"];
    [alert addButtonWithTitle:@"Share Display"];
    if (next) [alert addButtonWithTitle:@"Next Display"];
    long response = [alert runModal];
    if (response == 1001) return 1;
    if (response == 1002 && next) return 2;
    return 0;
}
@end
