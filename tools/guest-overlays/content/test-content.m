// SPDX-License-Identifier: GPL-3.0-or-later
#import "Content.h"
#import "AuthenticationView.h"
#import "Caret.h"
@interface ChangeCount : NSObject
@property int count;
@end
@implementation ChangeCount
- (void)changed:(id)notification { ++self.count; }
@end
@interface NSDate : NSObject
+ (instancetype)dateWithTimeIntervalSinceNow:(double)seconds;
@end
@interface NSRunLoop : NSObject
+ (instancetype)currentRunLoop;
- (void)runUntilDate:(NSDate *)date;
@end
static void waitForChange(ChangeCount *counter, int n) {
    for (int i = 0; i < 50 && counter.count < n; ++i)
        [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
}
static int checkCaret(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSString *key = @"DarlingPrefersNonBlinkingTextInsertionIndicator";
    BOOL initial = AXPrefersNonBlinkingTextInsertionIndicator();
    BOOL existed = [defaults objectForKey:key] != 0;
    ChangeCount *counter = [ChangeCount new];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:counter selector:@selector(changed:)
        name:AXPrefersNonBlinkingTextInsertionIndicatorDidChangeNotification object:0];
    [defaults setBool:!initial forKey:key];
    waitForChange(counter, 1);
    int changed = AXPrefersNonBlinkingTextInsertionIndicator() != initial;
    if (existed) [defaults setBool:initial forKey:key]; else [defaults removeObjectForKey:key];
    waitForChange(counter, 2);
    [center removeObserver:counter];
    return changed && counter.count == 2 && AXPrefersNonBlinkingTextInsertionIndicator() == initial;
}
extern int puts(const char *);
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
@end
@interface NSView (Visibility)
- (BOOL)isHidden;
@end
@interface NSString (Compare)
- (BOOL)isEqualToString:(NSString *)other;
@end
@interface NSMutableAttributedString : NSAttributedString
- (void)appendAttributedString:(NSAttributedString *)text;
@end
@interface NSKeyedArchiver : NSObject
+ (id)archivedDataWithRootObject:(id)object;
@end
@interface NSKeyedUnarchiver : NSObject
+ (id)unarchiveObjectWithData:(id)data;
@end
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        AXCustomContent *first = [AXCustomContent customContentWithLabel:@"By" value:@"Aarhus"];
        if (![first.label isEqualToString:@"By"] || ![first.value isEqualToString:@"Aarhus"] || first.importance) return 1;
        NSMutableAttributedString *value = [[NSMutableAttributedString alloc] initWithString:@"Å"];
        AXCustomContent *second = [AXCustomContent customContentWithAttributedLabel:first.attributedLabel
                                                                   attributedValue:value];
        [value appendAttributedString:first.attributedValue];
        if (![second.value isEqualToString:@"Å"]) return 2;
        second.importance = 1;
        AXCustomContent *copy = [second copy];
        second.importance = 0;
        if (copy.importance != 1 || ![copy.attributedValue.string isEqualToString:@"Å"]) return 3;
        id archive = [NSKeyedArchiver archivedDataWithRootObject:copy];
        AXCustomContent *restored = [NSKeyedUnarchiver unarchiveObjectWithData:archive];
        if (![restored.label isEqualToString:@"By"] || ![restored.value isEqualToString:@"Å"] ||
            restored.importance != 1) return 4;
        LAContext *context = [LAContext new];
        LAAuthenticationView *normal = [[LAAuthenticationView alloc] initWithContext:context];
        LAAuthenticationView *small = [[LAAuthenticationView alloc] initWithContext:context controlSize:1];
        if (!context || normal.context != context || small.context != context ||
            normal.controlSize || small.controlSize != 1 || !normal.isHidden || !small.isHidden) return 5;
        if (!checkCaret()) return 6;
        puts("AX caret preference and change notifications, immutable attributed copies, archive and unavailable biometric view passed");
    }
}
