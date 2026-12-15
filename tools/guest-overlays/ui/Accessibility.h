// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "Panels.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
#pragma clang assume_nonnull begin

typedef void (^AdjustmentHandler)(_Bool increment);
@interface DarlingAccessibilitySurface : NSView
@property(strong, nullable) NSString *accessibilityLabel;
@property(strong, nullable) NSString *accessibilityHelp;
@property(strong, nullable) NSString *accessibilityValue;
@property(strong, nullable) NSString *accessibilityIdentifier;
@property(copy, nullable) AdjustmentHandler adjustment;
@property(copy, nullable) void (^focusChanged)(_Bool focused);
@property(nonatomic, getter=isAccessibilityFocused) signed char accessibilityFocused;
@property signed char heading;
@property(getter=isAccessibilitySelected) signed char accessibilitySelected;
@property(getter=isAccessibilityEnabled) signed char accessibilityEnabled;
@property(getter=isAccessibilityElement) signed char accessibilityElement;
- (NSString *)accessibilityRole;
- (signed char)accessibilityPerformIncrement;
- (signed char)accessibilityPerformDecrement;
@end

#pragma clang assume_nonnull end
