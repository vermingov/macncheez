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
@class NSMenu;
typedef long CFIndex;
#define CFSTR(value) @value
extern unsigned char CFPreferencesGetAppBooleanValue(NSString *, NSString *, unsigned char *);
extern CFIndex CFArrayGetCount(const void *);
extern const void *CFArrayGetValueAtIndex(const void *, CFIndex);
enum { kCGSMenuBarStyleWindow = 1 };
extern int _CGSMenuBarStyle(void);
extern BOOL _CGSNativeConnectionPlacesMenuBar(void);
@interface NSAppleEventDescriptor:NSObject
- (unsigned int)eventClass;
- (unsigned int)eventID;
@end
@interface NSAppleEventManager:NSObject
+ (instancetype)sharedAppleEventManager;
- (NSAppleEventDescriptor *)currentAppleEvent;
@end
@interface NSApplication:NSObject
- (BOOL)_mayTakeInputFocus;
- (id)modalWindow;
@end
extern NSApplication *NSApp;
@interface NSWindow:NSObject
- (BOOL)isSheet;
+ (BOOL)_usesInWindowMenuBar;
- (void)platformWindow:(id)window frameChanged:(NSRect)frame didSize:(BOOL)didSize;
- (void)platformWindowExposed:(id)window inRect:(NSRect)rect;
- (BOOL)acceptsMouseMovedEvents;
- (void)setAcceptsMouseMovedEvents:(BOOL)value;
- (void)platformWindowActivated:(id)window displayIfNeeded:(BOOL)value;
- (void)platformWindowDeactivated:(id)window checkForAppDeactivation:(BOOL)check;
- (id)attachedSheet;
- (void)makeKeyAndOrderFront:(id)sender;
- (void)display;
- (void)setViewsNeedDisplay:(BOOL)value;
@end
@class WaylandDisplay;
@interface WaylandAppMenu:NSObject
- (instancetype)initWithDisplay:(WaylandDisplay *)display exporting:(BOOL)exporting;
- (void)setMainMenu:(NSMenu *)menu;
@end
@interface WaylandDisplay:NSObject {
    WaylandAppMenu *_appMenu;
    void *_windows;
}
- (void)flush;
- (void)windowActivated:(id)window;
- (void)applicationFocusMayHaveLeft;
- (BOOL)mappingForActivation;
@end
@interface CGWindow:NSObject
@end
@interface NSArray:NSObject
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)index;
- (BOOL)containsObject:(id)object;
@end
@interface NSMutableArray:NSArray
+ (instancetype)array;
- (void)addObject:(id)object;
- (void)replaceObjectAtIndex:(NSUInteger)index withObject:(id)object;
@end
@interface NSValue:NSObject
+ (instancetype)valueWithPointer:(const void *)ptr;
- (BOOL)isEqual:(id)object;
@end
@interface WaylandWindow:CGWindow {
    NSMutableArray *_subwindows;
    NSWindow *_delegate;
    WaylandDisplay *_display;
    NSRect _frame;
    NSUInteger _pendingActivationReports;
    BOOL _reportForced;
    BOOL _reportingActivation;
}
- (BOOL)wantsLayerSurface;
- (void)updateInputMethodSpot;
- (void)updateApplicationMenu;
- (void)flushBuffer;
@end
@interface WaylandWindow (ResizeDisplay)
- (void)reportActivationDisplayingIfNeeded:(BOOL)value;
@end
