// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "Panels.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
#pragma clang assume_nonnull begin
@interface DarlingToolbar : NSObject
- (void)attach:(NSView *)host toWindow:(NSWindow *)window;
- (void)detach;
@end
NSView *_Nullable primaryToolbarView(NSWindow *window);
#pragma clang assume_nonnull end
