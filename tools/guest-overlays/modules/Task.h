// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#ifdef __OBJC__
#import "../FoundationABI.h"
#import "Signing.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
@interface NSTask : NSObject
@end
typedef int (^DarlingIdentityCheck)(SecStaticCodeRef _Nonnull);
extern void setTaskCheck(NSTask * _Nonnull, id _Nullable, DarlingIdentityCheck _Nullable);
extern id _Nullable taskConstraint(NSTask * _Nonnull);
#endif
