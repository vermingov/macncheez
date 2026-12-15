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
