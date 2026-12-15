// SPDX-License-Identifier: GPL-3.0-or-later
#import "Panels.h"
extern NSString *NSApplicationDidUpdateNotification;
@interface NSNotificationCenter : NSObject
+ (instancetype)defaultCenter;
- (void)addObserver:(id)obj selector:(SEL)action name:(NSString *)name object:(id)sender;
- (void)removeObserver:(id)obj;
@end
@interface NSButton (Checkbox)
- (void)setTarget:(id)target;
- (void)setAction:(SEL)action;
- (void)setButtonType:(unsigned long)type;
- (void)setTitle:(NSString *)title;
- (void)setAllowsMixedState:(signed char)value;
- (void)setState:(long)value;
- (void)setEnabled:(signed char)value;
- (signed char)isEnabled;
@end
@implementation DarlingCheckbox {
    ToggleRead _read;
    ToggleChange _change;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        [self setButtonType:3]; // NSButtonTypeSwitch
        [self setTitle:@""];
        [self setTarget:self];
        [self setAction:@selector(activate:)];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh:)
            name:NSApplicationDidUpdateNotification object:[NSApplication sharedApplication]];
    }
    return self;
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)bindValue:(ToggleRead)read change:(ToggleChange)change enabled:(_Bool)enabled {
    _read = read;
    _change = change;
    [self setEnabled:enabled];
    [self refresh:0];
}
- (void)activate:(id)sender {
    if (_change && [self isEnabled]) _change();
    [self refresh:0];
}
- (void)refresh:(id)sender {
    if (!_read) return;
    long state = _read();
    if (state == [self state]) return;
    [self setAllowsMixedState:state < 0];
    [self setState:state];
}
@end

@implementation DarlingRadio
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        [self setButtonType:4]; // NSButtonTypeRadio
        [self setTitle:@""];
    }
    return self;
}
@end
