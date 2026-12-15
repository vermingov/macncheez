// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "Panels.h"
@protocol NSApplicationDelegate
@end
@class NSNotification;
typedef _Bool (*HasWindowScenes)(void);
__attribute__((visibility("hidden")))
void prepareMenuLifecycle(Class _Nonnull delegateType, HasWindowScenes _Nonnull hasWindows);
