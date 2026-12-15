// SPDX-License-Identifier: GPL-3.0-or-later
#import "Accessibility.h"

// Expose the element via the native view hierarchy, without introducing
// another mouse target over the control described by the attachment.
@implementation DarlingAccessibilitySurface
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
