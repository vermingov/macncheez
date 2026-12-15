// SPDX-License-Identifier: GPL-3.0-or-later
#import "AuthenticationView.h"
@interface NSView (Visibility)
- (void)setHidden:(BOOL)hidden;
@end

@implementation LAAuthenticationView
- (instancetype)initWithContext:(LAContext *)context {
    return [self initWithContext:context controlSize:0];
}
- (instancetype)initWithContext:(LAContext *)context controlSize:(unsigned long)size {
    if (!context) return 0;
    if ((self = [super initWithFrame:(NSRect){0}])) {
        _context = context;
        _controlSize = size;
        // The guest has no biometric provider. Never show a prompt or
        // suggest a verified identity when authentication is unavailable.
        [self setHidden:1];
    }
    return self;
}
@end
