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
static inline NSSplitView *_Nullable findSplit(NSView *_Nonnull parent) {
    if ([parent isKindOfClass:[NSSplitView class]]) return (NSSplitView *)parent;
    NSArray *children = [parent subviews];
    for (unsigned long i = 0; i < [children count]; ++i) {
        NSSplitView *view = findSplit([children objectAtIndex:i]);
        if (view) return view;
    }
    return 0;
}
static inline NSWindow *_Nonnull attachPanel(NSView *_Nonnull view) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:view.frame styleMask:0 backing:2 defer:0];
    [[window contentView] addSubview:view];
    return window;
}
