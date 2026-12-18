// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "Panels.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
#pragma clang assume_nonnull begin
@interface NSView (CommandHandling)
- (void)setFocusRingType:(unsigned long)type;
- (signed char)performKeyEquivalent:(id)event;
@end
@interface DarlingCommandScope : NSView
@property(strong, nullable) NSView *host;
@property(copy, nullable) void (^exitCommand)(void);
@property(copy, nullable) void (^focusChanged)(_Bool focused);
@property _Bool focusable;
- (void)requestFocus:(_Bool)focused;
- (void)cancelOperation:(id _Nullable)sender;
@end
#pragma clang assume_nonnull end
