// SPDX-License-Identifier: GPL-3.0-or-later
#import "test-lifecycle.h"
extern int puts(const char *), fflush(void *);
extern void exit(int) __attribute__((noreturn));
@interface NSObject (DelayedAction)
- (void)performSelector:(SEL)action withObject:(id)object afterDelay:(double)delay;
@end
@interface NSStatusBar (Lifecycle)
+ (signed char)_hasStatusItems;
@end
@interface NSApplication (Lifecycle)
- (void)updateWindows;
@end
static __weak TestDelegate *used;
static __weak DarlingStatusRegistration *status;
static int will, did, taps;
static _Bool inserted = 1;
_Bool menuInserted(void) { return inserted; }
void recordMenuAction(void) { taps++; }
void markBody(TestDelegate *delegate, DarlingStatusRegistration *item) {
    used = delegate;
    status = item;
}
@implementation TestDelegate
- (void)applicationWillFinishLaunching:(id)notification {
    if (did) exit(2);
    will++;
}
- (void)applicationDidFinishLaunching:(id)notification {
    did++;
    [self performSelector:@selector(checkMenu:) withObject:0 afterDelay:0.35];
}
- (void)checkMenu:(id)sender {
    if (used != self) exit(3);
    if (will != 1 || did != 1) exit(4);
    if (![NSStatusBar _hasStatusItems] || !status.item) exit(5);
    NSMenu *menu = status.item.menu;
    if (menu.numberOfItems != 1 || [menu indexOfItemWithTitle:@"Ready"] != 0) exit(6);
    [menu performActionForItemAtIndex:0];
    if (taps != 1) exit(7);
    inserted = 0;
    [[NSApplication sharedApplication] updateWindows];
    if ([NSStatusBar _hasStatusItems] || status.item) exit(8);
    inserted = 1;
    [[NSApplication sharedApplication] updateWindows];
    if (![NSStatusBar _hasStatusItems] || !status.item) exit(9);
    puts("SwiftUI App delivered both delegate callbacks and mounted, activated, hid and restored its only menu");
    fflush(0);
    exit(0);
}
@end
