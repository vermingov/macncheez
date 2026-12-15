// SPDX-License-Identifier: GPL-3.0-or-later
#import "Lifecycle.h"

// Only the pinned OpenSwiftUI AppDelegate is supplied here. Its AppKit
// entry point subscripts the first window scene without checking the count.
// Save that implementation for all launches that actually have windows.
typedef void (*LaunchCallback)(id, SEL, NSNotification *);
typedef id (*Implementation)(id, SEL, ...);
extern void *class_getInstanceMethod(Class, SEL);
extern Implementation method_setImplementation(void *, Implementation);
extern void dispatch_once(long *, void (^)(void));
@interface NSObject (Lifecycle)
- (id)forwardingTargetForSelector:(SEL)action;
- (signed char)respondsToSelector:(SEL)action;
- (void)applicationWillFinishLaunching:(NSNotification *)note;
@end

static LaunchCallback original;
static HasWindowScenes needsWindow;
static void launch(id owner, SEL action, NSNotification *note) {
    if (needsWindow()) original(owner, action, note);
    // AppKit otherwise forwards only callbacks the SwiftUI delegate does
    // not implement itself. Preserve delivery to the adapted delegate.
    id target = [owner forwardingTargetForSelector:action];
    if (target && target != owner && [target respondsToSelector:action])
        [target applicationWillFinishLaunching:note];
}

void prepareMenuLifecycle(Class delegateType, HasWindowScenes hasWindows) {
    static long once;
    dispatch_once(&once, ^{
        void *method = class_getInstanceMethod(delegateType, @selector(applicationWillFinishLaunching:));
        if (!method) return;
        needsWindow = hasWindows;
        original = (LaunchCallback)method_setImplementation(method, (Implementation)launch);
    });
}
