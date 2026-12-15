// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "FoundationABI.h"
typedef signed char BOOL;
typedef struct { double x, y; } NSPoint;
typedef struct { double width, height; } NSSize;
typedef struct { NSPoint origin; NSSize size; } NSRect;
@class NSWindow, NSTimer, NSColor, NSCoder;
@interface NSObject (Introspection)
- (id)copy;
+ (BOOL)respondsToSelector:(SEL)selector;
@end
@interface NSView : NSObject
- (instancetype)initWithFrame:(NSRect)frame;
- (instancetype)initWithCoder:(NSCoder *)coder;
- (void)setFrame:(NSRect)frame;
- (void)setFrameOrigin:(NSPoint)origin;
- (void)setFrameSize:(NSSize)size;
- (NSRect)bounds;
- (NSWindow *)window;
- (void)viewDidMoveToWindow;
- (void)setNeedsDisplay:(BOOL)flag;
- (void)drawRect:(NSRect)dirty;
- (void)addSubview:(NSView *)child;
- (void)removeFromSuperview;
@end
@interface NSColor : NSObject
+ (NSColor *)textInsertionPointColor;
+ (NSColor *)textColor;
+ (NSColor *)redColor;
- (void)setFill;
@end
typedef long NSTextInsertionIndicatorDisplayMode;
enum {
    NSTextInsertionIndicatorDisplayModeAutomatic,
    NSTextInsertionIndicatorDisplayModeHidden,
    NSTextInsertionIndicatorDisplayModeVisible
};
typedef unsigned long NSTextInsertionIndicatorAutomaticModeOptions;
enum { NSTextInsertionIndicatorAutomaticModeOptionsShowEffectsView = 1 };
@interface NSTextInsertionIndicator : NSView
@property(nonatomic) NSTextInsertionIndicatorDisplayMode displayMode;
@property(nonatomic, copy) NSColor *color;
@property(nonatomic) NSTextInsertionIndicatorAutomaticModeOptions automaticModeOptions;
@property(nonatomic, copy) void (^effectsViewInserter)(NSView *);
@end
