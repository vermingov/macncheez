// SPDX-License-Identifier: GPL-3.0-or-later
#import "Lifecycle.h"
@interface TestDelegate : NSObject <NSApplicationDelegate>
@end
extern void markBody(TestDelegate *_Nonnull delegate, DarlingStatusRegistration *_Nonnull item);
extern _Bool menuInserted(void);
extern void recordMenuAction(void);
