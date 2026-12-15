// SPDX-License-Identifier: GPL-3.0-or-later
#import "Accessibility.h"

// Expose the element via the native view hierarchy, without introducing
// another mouse target over the control described by the attachment.
@implementation DarlingAccessibilitySurface {
    _Bool _pendingFocus;
}
@synthesize accessibilityFocused = _accessibilityFocused;
static __weak DarlingAccessibilitySurface *focusedSurface;
- (void)setAccessibilityFocused:(signed char)value {
    _pendingFocus = value && _accessibilityElement && _accessibilityEnabled && ![self window];
    if (value && (!_accessibilityElement || !_accessibilityEnabled || _pendingFocus)) return;
    if (_accessibilityFocused == !!value) return;
    if (value) {
        [focusedSurface setAccessibilityFocused:0];
        focusedSurface = self;
    } else if (focusedSurface == self) {
        focusedSurface = 0;
    }
    _accessibilityFocused = !!value;
    if (_focusChanged) _focusChanged(_accessibilityFocused);
}
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (![self window]) self.accessibilityFocused = 0;
    else if (_pendingFocus) self.accessibilityFocused = 1;
}
- (NSView *)hitTest:(CGPoint)point { return 0; }
- (NSString *)accessibilityRole {
    if (_heading) return @"AXHeading";
    if (_adjustment) return @"AXSlider";
    return @"AXGroup";
}
- (signed char)adjust:(_Bool)increment {
    if (!_accessibilityEnabled || !_accessibilityElement || !_adjustment || ![self window]) return 0;
    _adjustment(increment);
    return 1;
}
- (signed char)accessibilityPerformIncrement { return [self adjust:1]; }
- (signed char)accessibilityPerformDecrement { return [self adjust:0]; }
@end

@interface NSArray (GuestLabels)
+ (instancetype)array;
@end
@interface NSMutableArray : NSArray
+ (instancetype)array;
- (void)addObject:(id)object;
- (NSString *)componentsJoinedByString:(NSString *)separator;
@end
@interface NSView (AccessibilityProperties)
- (NSString *)accessibilityLabel;
- (id)accessibilityValue;
- (signed char)respondsToSelector:(SEL)selector;
- (signed char)accessibilityPerformIncrement;
- (signed char)accessibilityPerformDecrement;
@end

@implementation DarlingAccessibilityGroup
- (void)setFrameSize:(CGSize)size {
    [super setFrameSize:size];
    _displayHost.frame = self.bounds;
    _semanticHost.frame = self.bounds;
}
- (void)layout {
    [super layout];
    [_displayHost layout];
    [_semanticHost layout];
}
- (signed char)isAccessibilityElement { return !_semanticHost; }
- (NSString *)accessibilityRole { return @"AXGroup"; }
- (NSArray *)accessibilityChildren {
    if (_semanticHost) return [_semanticHost accessibilityChildren];
    return _behavior == 1 ? [_displayHost accessibilityChildren] : [NSArray array];
}
- (NSString *)joined:(signed char)values {
    if (_behavior != 2 || _semanticHost) return 0;
    NSMutableArray *parts = [NSMutableArray array];
    NSArray *items = [_displayHost accessibilityChildren];
    for (long i = 0; i < items.count; ++i) {
        NSView *item = [items objectAtIndex:i];
        id part = values ? [item accessibilityValue] : [item accessibilityLabel];
        if (part && [part isKindOfClass:[NSString class]]) [parts addObject:part];
    }
    return [parts count] ? [parts componentsJoinedByString:@", "] : 0;
}
- (NSString *)accessibilityLabel { return [self joined:0]; }
- (NSString *)accessibilityValue { return [self joined:1]; }
- (signed char)adjust:(_Bool)increment {
    if (_behavior != 2 || _semanticHost || ![self window]) return 0;
    NSArray *items = [_displayHost accessibilityChildren];
    SEL action = increment ? @selector(accessibilityPerformIncrement) : @selector(accessibilityPerformDecrement);
    for (long i = 0; i < items.count; ++i) {
        NSView *item = [items objectAtIndex:i];
        if ([item respondsToSelector:action] &&
            (increment ? [item accessibilityPerformIncrement] : [item accessibilityPerformDecrement])) return 1;
    }
    return 0;
}
- (signed char)accessibilityPerformIncrement { return [self adjust:1]; }
- (signed char)accessibilityPerformDecrement { return [self adjust:0]; }
@end
