// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../FoundationABI.h"
#import "../modules/Geometry.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
#pragma clang assume_nonnull begin
@interface NSView : NSObject
- (instancetype)initWithFrame:(CGRect)frame;
- (void)removeFromSuperview;
- (void)layout;
- (CGRect)convertRect:(CGRect)rect fromView:(NSView *)view;
- (NSView *_Nullable)superview;
- (void)addSubview:(NSView *)child;
@property CGRect frame;
@property(readonly) CGRect bounds;
@end
@interface NSSplitView : NSView
- (void)setVertical:(signed char)value;
- (void)setDividerStyle:(long)style;
- (void)adjustSubviews;
- (void)setPosition:(double)position ofDividerAtIndex:(int)index;
- (double)dividerThickness;
@end
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
@end
@interface NSArray : NSObject
- (unsigned long)count;
- (NSView *)objectAtIndex:(unsigned long)index;
@end
@interface NSView (Panels)
- (NSArray *)subviews;
@end
static inline NSSplitView *newHorizontalSplit(void) __attribute__((ns_returns_retained));
static inline NSSplitView *newHorizontalSplit(void) {
    NSSplitView *split = [[NSSplitView alloc] initWithFrame:(CGRect){0}];
    [split setVertical:1];
    [split setDividerStyle:2];
    return split;
}
static inline long paneCount(NSSplitView *view) { return [[view subviews] count]; }
static inline NSView *pane(NSSplitView *view, long index) { return [[view subviews] objectAtIndex:index]; }
static inline void initializeApp(void) { [NSApplication sharedApplication]; }
#pragma clang assume_nonnull end
@interface NSObject (PanelType)
+ (Class)class;
- (signed char)isKindOfClass:(Class)cls;
@end
@interface NSWindow : NSObject
- (instancetype)initWithContentRect:(CGRect)rect styleMask:(unsigned long)style backing:(unsigned long)backing defer:(signed char)defer;
- (NSView *)contentView;
@end
static inline NSWindow *_Nonnull attachPanel(NSView *_Nonnull view) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:view.frame styleMask:0 backing:2 defer:0];
    [[window contentView] addSubview:view];
    return window;
}

#pragma clang assume_nonnull begin
@class NSScrollView;
@interface NSView (Scroll)
- (void)setFrameSize:(CGSize)size;
- (void)viewDidMoveToWindow;
- (void)viewDidMoveToSuperview;
- (void)invalidateIntrinsicContentSize;
- (CGSize)intrinsicContentSize;
- (CGRect)visibleRect;
- (NSScrollView *_Nullable)enclosingScrollView;
- (void)setPostsBoundsChangedNotifications:(signed char)value;
@end
@interface NSClipView : NSView
- (void)scrollToPoint:(CGPoint)position;
@end
@class NSEvent;
typedef void (^ScrollObserver)(int, int, CGRect, CGRect, CGSize, CGSize);
@interface NSScrollView : NSView
- (void)scrollWheel:(NSEvent *)event;
- (void)setDocumentView:(NSView *)child;
- (NSView *_Nullable)documentView;
- (NSClipView *)contentView;
- (CGSize)contentSize;
- (signed char)hasVerticalScroller;
- (void)setHasVerticalScroller:(signed char)value;
- (void)setHasHorizontalScroller:(signed char)value;
- (void)reflectScrolledClipView:(NSClipView *)clip;
@end
@interface DarlingScroll : NSScrollView
- (void)setInitialAnchor:(CGPoint)initial resizeAnchor:(CGPoint)resize;
- (void)setObserver:(ScrollObserver _Nullable)observer;
- (void)setPositionUpdate:(void (^_Nullable)(DarlingScroll *))update;
- (void)applyPosition:(id)request x:(double)x y:(double)y edge:(int)edge;
- (void)resizeDocument;
@end
@interface DarlingRows : NSView
@property _Bool fillWidth;
- (void)refreshRows;
- (void)setIdentifiers:(id)value;
- (id _Nullable)identifiers;
- (CGRect)frameForRow:(long)index;
@end
typedef NSView *_Nonnull (^RowProvider)(long);
extern void setRows(DarlingRows *, long count, double gap, double alignment, RowProvider);
extern void configureScroll(DarlingScroll *, NSView *, int axes, int indicators);
#pragma clang assume_nonnull end
static inline NSView *_Nullable findChild(NSView *_Nonnull parent, Class _Nonnull cls) {
    if ([parent isKindOfClass:cls]) return parent;
    NSArray *children = [parent subviews];
    for (unsigned long i = 0; i < [children count]; ++i) {
        NSView *view = findChild([children objectAtIndex:i], cls);
        if (view) return view;
    }
    return 0;
}
static inline NSView *_Nonnull childAt(NSView *_Nonnull parent, long index) { return [[parent subviews] objectAtIndex:index]; }
static inline long childCount(NSView *_Nonnull parent) { return [[parent subviews] count]; }

#pragma clang assume_nonnull begin
@interface NSTextView : NSView
- (void)setRichText:(signed char)value;
- (void)setVerticallyResizable:(signed char)value;
- (void)setHorizontallyResizable:(signed char)value;
- (void)setEditable:(signed char)value;
- (void)setString:(NSString *)value;
- (NSString *)string;
- (void)setDelegate:(id _Nullable)delegate;
- (void)didChangeText;
@end
@interface DarlingEditor : NSScrollView
@end
typedef void (^TextChange)(const unsigned short *_Nonnull, long);
extern void setEditor(DarlingEditor *, const unsigned short *_Nullable, long, TextChange);
#pragma clang assume_nonnull end

#pragma clang assume_nonnull begin
@class NSMenu;
@interface NSMenuItem : NSObject
+ (instancetype)separatorItem;
- (instancetype)initWithTitle:(NSString *)title action:(SEL _Nullable)action keyEquivalent:(NSString *)key;
- (void)setTarget:(id)target;
- (void)setView:(NSView *)view;
- (void)setEnabled:(signed char)value;
- (void)setSubmenu:(NSMenu *)submenu;
- (NSMenu *_Nullable)submenu;
- (NSString *)title;
@end
@interface NSMenu : NSObject
- (instancetype)initWithTitle:(NSString *)title;
- (void)addItem:(NSMenuItem *)item;
- (void)insertItem:(NSMenuItem *)item atIndex:(long)i;
- (void)removeItem:(NSMenuItem *)item;
- (long)indexOfItem:(NSMenuItem *)item;
- (long)indexOfItemWithTitle:(NSString *)title;
- (long)numberOfItems;
- (void)setAutoenablesItems:(signed char)value;
- (void)performActionForItemAtIndex:(long)i;
- (NSMenuItem *)itemAtIndex:(long)i;
@end
@interface NSApplication (Commands)
- (void)setMainMenu:(NSMenu *)menu;
- (NSMenu *_Nullable)mainMenu;
@end
@interface NSPopUpButton : NSView
- (instancetype)initWithFrame:(CGRect)frame pullsDown:(signed char)flag;
- (void)setMenu:(NSMenu *)menu;
- (NSMenu *)menu;
@end
extern void *_Nullable OAGSubgraphGetCurrent(void);
@interface DarlingMenuRegistration : NSObject
- (void)remove;
- (instancetype)init;
@end
typedef void (^MenuAction)(void);
void performMenuUpdate(MenuAction);
NSMenu *createSubmenu(NSString *title);
void addMenuButton(NSMenu *, NSString *, MenuAction);
void addMenuText(NSMenu *, NSString *);
void addMenuChild(NSMenu *, NSString *, NSMenu *);
void addMenuView(NSMenu *, NSView *);
void addMenuLine(NSMenu *);
void installCommand(DarlingMenuRegistration *, NSString *, NSMenu *);
void configurePopup(NSPopUpButton *, NSString *, NSMenu *);
#pragma clang assume_nonnull end

#pragma clang assume_nonnull begin
@interface NSStatusItem : NSObject
- (void)setTitle:(NSString *)title;
- (void)setMenu:(NSMenu *)menu;
- (NSMenu *_Nullable)menu;
@end
@interface NSStatusBar : NSObject
+ (instancetype)systemStatusBar;
- (NSStatusItem *)statusItemWithLength:(double)length;
- (void)removeStatusItem:(NSStatusItem *)item;
@end
@interface DarlingStatusRegistration : NSObject
- (instancetype)init;
- (NSStatusItem *_Nullable)item;
- (void)remove;
@end
void configureStatus(DarlingStatusRegistration *, NSString *, NSMenu *, _Bool (^inserted)(void));
#pragma clang assume_nonnull end

#pragma clang assume_nonnull begin
@interface NSTimer : NSObject
- (void)invalidate;
@end
typedef _Bool (^AnimationStep)(double);
extern double CACurrentMediaTime(void);
extern NSTimer *startAnimationTimer(AnimationStep);
#pragma clang assume_nonnull end

#pragma clang assume_nonnull begin
@interface NSCursor : NSObject
+ (instancetype)pointingHandCursor;
+ (instancetype)arrowCursor;
+ (instancetype)IBeamCursor;
+ (instancetype)IBeamCursorForVerticalLayout;
+ (instancetype)openHandCursor;
+ (instancetype)closedHandCursor;
+ (instancetype)crosshairCursor;
@end
@interface NSTrackingArea : NSObject
- (instancetype)initWithRect:(CGRect)bounds options:(unsigned long)options owner:(id)owner userInfo:(id _Nullable)info;
- (unsigned long)options;
- (id)owner;
@end
@interface NSView (Hover)
- (void)resetCursorRects;
- (void)addCursorRect:(CGRect)rect cursor:(NSCursor *)cursor;
- (void)addTrackingArea:(NSTrackingArea *)area;
- (void)removeTrackingArea:(NSTrackingArea *)area;
- (NSArray *)trackingAreas;
- (NSWindow *_Nullable)window;
- (CGPoint)convertPoint:(CGPoint)point fromView:(NSView *_Nullable)view;
- (CGPoint)convertPoint:(CGPoint)point toView:(NSView *_Nullable)view;
- (NSView *_Nullable)hitTest:(CGPoint)point;
- (signed char)isFlipped;
@end
@interface NSWindow (Hover)
- (void)invalidateCursorRectsForView:(NSView *)view;
- (void)resetCursorRects;
- (signed char)acceptsMouseMovedEvents;
- (void)setAcceptsMouseMovedEvents:(signed char)value;
@end
typedef void (^HoverUpdate)(_Bool inside, CGPoint windowPoint);
@interface DarlingTrackingSurface : NSView
- (void)setCursor:(NSCursor *_Nullable)cursor;
- (void)trackMovement:(_Bool)moves update:(HoverUpdate _Nullable)update;
@end
extern CGPoint hoverPosition(NSView *view, CGPoint windowPoint, NSView *_Nullable origin, _Bool global);
#pragma clang assume_nonnull end
@interface NSView (Opacity)
- (double)alphaValue;
@end
#pragma clang assume_nonnull begin
@interface NSWindow (Presentation)
- (NSWindow *_Nullable)attachedSheet;
- (void)endSheet:(NSWindow *)window;
- (void)close;
@end
typedef void (^PresentationUpdate)(NSWindow *_Nullable, _Bool);
@interface DarlingPresentationAnchor : NSView
- (void)configure:(PresentationUpdate _Nullable)update;
@end
extern NSWindow *createSheet(NSView *host);
extern void showSheet(NSWindow *parent, NSWindow *sheet, void (^completion)(void));
#pragma clang assume_nonnull end

#pragma clang assume_nonnull begin
@interface NSWindow (Scene)
- (CGRect)frame;
- (signed char)isVisible;
@end
extern NSWindow *createSceneWindow(NSView *view, CGSize preferredSize);
extern void showSceneWindow(NSWindow *window, void (^closed)(void));
extern void raiseSceneWindow(NSWindow *window);
#pragma clang assume_nonnull end

@interface DarlingSelection : NSView
- (void)observeSelection:(_Bool (^_Nullable)(void))query;
- (signed char)isAccessibilitySelected;
@end

#pragma clang assume_nonnull begin
@interface NSButton : NSView
- (void)performClick:(id _Nullable)sender;
- (long)state;
@end
typedef long (^ToggleRead)(void);
typedef void (^ToggleChange)(void);
@interface DarlingCheckbox : NSButton
- (void)bindValue:(ToggleRead _Nullable)read change:(ToggleChange _Nullable)change enabled:(_Bool)enabled;
@end
#pragma clang assume_nonnull end
@interface DarlingRadio : DarlingCheckbox
@end
#pragma clang assume_nonnull begin
@interface NSPopover : NSObject
- (void)close;
- (signed char)isShown;
- (CGRect)positioningRect;
@end
@interface DarlingPopover : NSPopover
- (void)showContent:(NSView *)content anchor:(NSView *)anchor rect:(CGRect)rect
          arrowEdge:(long)edge detachable:(_Bool)detachable;
@end
#pragma clang assume_nonnull end

#pragma clang assume_nonnull begin
@interface NSView (GuestResponder)
- (void)setMenu:(NSMenu *_Nullable)menu;
- (NSMenu *_Nullable)menuForEvent:(id _Nullable)event;
- (signed char)acceptsFirstMouse:(id _Nullable)event;
- (signed char)acceptsFirstResponder;
- (signed char)becomeFirstResponder;
- (signed char)resignFirstResponder;
- (void)keyDown:(id)event;
- (id _Nullable)nextResponder;
@end
@interface NSWindow (GuestResponder)
- (signed char)makeFirstResponder:(NSView *_Nullable)view;
- (id _Nullable)firstResponder;
@end
#pragma clang assume_nonnull end
@interface NSScrollView (ScrollBackground)
- (void)setDrawsBackground:(signed char)value;
- (signed char)drawsBackground;
@end
@interface NSTextView (ScrollBackground)
- (void)setDrawsBackground:(signed char)value;
- (signed char)drawsBackground;
@end
#pragma clang assume_nonnull begin
@interface NSTextField : NSView
- (void)setStringValue:(NSString *)value;
- (NSString *)stringValue;
- (void)setPlaceholderString:(NSString *_Nullable)placeholder;
- (NSString *_Nullable)placeholderString;
- (void)setDelegate:(id _Nullable)delegate;
- (void)setEnabled:(signed char)value;
- (signed char)isEnabled;
@end
@interface DarlingLineField : NSTextField
@property(copy, nullable) NSString *accessibilityLabel;
@property(copy, nullable) TextChange publish;
- (void)controlTextDidChange:(id _Nullable)note;
@end
extern void setLineField(DarlingLineField *, const unsigned short *_Nullable, long, TextChange);
#pragma clang assume_nonnull end
