// SPDX-License-Identifier: GPL-3.0-or-later
#import "Commands.h"

@protocol CommandEvent
- (unsigned long)type;
- (unsigned long)modifierFlags;
- (NSString *)charactersIgnoringModifiers;
@end
@interface NSString (CommandKey)
- (signed char)isEqualToString:(NSString *)other;
@end
@interface NSObject (CommandChain)
- (signed char)tryToPerform:(SEL)action with:(id)sender;
@end

@implementation DarlingCommandScope {
    _Bool _pendingFocus;
}
- (void)setFrameSize:(CGSize)size {
    [super setFrameSize:size];
    _host.frame = self.bounds;
}
- (void)layout {
    [super layout];
    [_host layout];
}
- (signed char)acceptsFirstResponder { return _focusable; }
- (signed char)becomeFirstResponder {
    if (!_focusable || ![super becomeFirstResponder]) return 0;
    if (_focusChanged) _focusChanged(1);
    return 1;
}
- (signed char)resignFirstResponder {
    if (![super resignFirstResponder]) return 0;
    if (_focusChanged) _focusChanged(0);
    return 1;
}
- (void)requestFocus:(_Bool)focused {
    NSWindow *window = [self window];
    _pendingFocus = focused && !window;
    if (!window) return;
    if (focused && _focusable && [window firstResponder] != self) [window makeFirstResponder:self];
    if (!focused && [window firstResponder] == self) [window makeFirstResponder:0];
}
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    if (_pendingFocus && [self window]) [self requestFocus:1];
}
- (_Bool)containsFocus {
    id responder = [[self window] firstResponder];
    if (![responder isKindOfClass:[NSView class]]) return 0;
    for (NSView *view = responder; view; view = [view superview])
        if (view == self) return 1;
    return 0;
}
- (void)cancelOperation:(id)sender {
    if (_exitCommand && [self containsFocus]) _exitCommand();
    else [[self nextResponder] tryToPerform:_cmd with:sender];
}
- (signed char)performKeyEquivalent:(id)event {
    if ([super performKeyEquivalent:event]) return 1;
    id<CommandEvent> key = event;
    if (!_exitCommand || [key type] != 10 || ([key modifierFlags] & 0x1e0000) ||
        ![[key charactersIgnoringModifiers] isEqualToString:@"\033"] || ![self containsFocus]) return 0;
    _exitCommand();
    return 1;
}
@end
