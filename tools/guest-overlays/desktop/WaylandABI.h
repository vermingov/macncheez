// SPDX-License-Identifier: GPL-3.0-or-later
// For the standalone x86-64 category only. The non-fragile runtime resolves
// the offsets from the backend. No instance storage is defined here.
#import "FoundationABI.h"
typedef unsigned long NSUInteger;
typedef signed char BOOL;
#define NO ((BOOL)0)
#define YES ((BOOL)1)
#define nil ((id)0)
typedef struct { double x,y; } Point;
typedef struct { double width,height; } Size;
typedef struct { Point origin; Size size; } NSRect;
#define NSMakeRect(a,b,c,d) ((NSRect){{a,b},{c,d}})
@interface NSNumber:NSObject
- (NSUInteger)unsignedIntegerValue;
@end
@interface NSWindow:NSObject
- (void)platformWindow:(id)window frameChanged:(NSRect)frame didSize:(BOOL)didSize;
- (void)platformWindowExposed:(id)window inRect:(NSRect)rect;
- (void)platformWindowDeactivated:(id)window checkForAppDeactivation:(BOOL)check;
- (id)attachedSheet;
- (void)makeKeyAndOrderFront:(id)sender;
- (void)display;
- (void)setViewsNeedDisplay:(BOOL)value;
@end
@interface WaylandDisplay:NSObject
- (void)windowActivated:(id)window;
- (void)applicationFocusMayHaveLeft;
@end
@interface CGWindow:NSObject
@end
@interface WaylandWindow:CGWindow {
    NSWindow *_delegate;
    WaylandDisplay *_display;
    NSRect _frame;
    NSUInteger _pendingActivationReports;
    BOOL _reportForced;
}
- (void)flushBuffer;
- (void)reportActivationDisplayingIfNeeded:(BOOL)value;
@end
