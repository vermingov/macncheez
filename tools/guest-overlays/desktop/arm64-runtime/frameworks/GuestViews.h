// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../../../FoundationABI.h"
#include "../../../modules/Geometry.h"
@interface NSScreen : NSObject
- (CGRect)auxiliaryTopLeftArea __attribute__((swift_name("leftAccessoryRect()")));
- (CGRect)auxiliaryTopRightArea __attribute__((swift_name("rightAccessoryRect()")));
@end
@interface NSImageView : NSObject
@end
void MCSymbolAnimation(NSImageView *_Nonnull view, int direction, long count, double delay, _Bool animated);
