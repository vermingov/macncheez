// SPDX-License-Identifier: GPL-3.0-or-later
#import "Toolbar.h"

@interface NSToolbarItem : NSObject
- (instancetype)initWithItemIdentifier:(NSString *)identifier;
- (void)setView:(NSView *)view;
- (NSView *)view;
- (void)setMinSize:(CGSize)size;
- (void)setMaxSize:(CGSize)size;
@end
@interface NSToolbar : NSObject
- (instancetype)initWithIdentifier:(NSString *)identifier;
- (void)setVisible:(signed char)value;
- (void)setDelegate:(id)delegate;
- (void)setDisplayMode:(unsigned long)mode;
- (NSArray *)items;
@end
@interface NSWindow (Toolbar)
- (void)setToolbar:(NSToolbar *)toolbar;
- (NSToolbar *)toolbar;
@end
@interface NSArray (Toolbar)
+ (instancetype)arrayWithObject:(id)object;
@end

@implementation DarlingToolbar {
    __weak NSWindow *_window;
    NSToolbar *_bar, *_previous;
    NSToolbarItem *_group;
}
- (NSArray *)toolbarDefaultItemIdentifiers:(NSToolbar *)toolbar {
    return [NSArray arrayWithObject:@"SwiftUI.primaryAction"];
}
- (NSArray *)toolbarAllowedItemIdentifiers:(NSToolbar *)toolbar {
    return [self toolbarDefaultItemIdentifiers:toolbar];
}
- (NSToolbarItem *)toolbar:(NSToolbar *)toolbar itemForItemIdentifier:(NSString *)identifier
                willBeInsertedIntoToolbar:(signed char)insert {
    return _group;
}
- (void)attach:(NSView *)host toWindow:(NSWindow *)window {
    if (_window != window) {
        [self detach];
        _window = window;
        _previous = [window toolbar];
        _bar = [[NSToolbar alloc] initWithIdentifier:@"SwiftUI.toolbar"];
        _group = [[NSToolbarItem alloc] initWithItemIdentifier:@"SwiftUI.primaryAction"];
        [_bar setDelegate:self];
        [_bar setDisplayMode:2];
    }
    CGSize size = [host intrinsicContentSize];
    if (!(size.width > 0 && size.width < 65536)) size.width = 32;
    if (!(size.height > 0 && size.height < 65536)) size.height = 24;
    [host setFrameSize:size];
    [_group setView:host];
    [_group setMinSize:size];
    [_group setMaxSize:size];
    if ([window toolbar] != _bar) {
        [window setToolbar:_bar];
        [_bar setVisible:1];
    }
    [host layout];
}
- (void)detach {
    NSWindow *window = _window;
    if (_bar && [window toolbar] == _bar) [window setToolbar:_previous];
    [_bar setDelegate:0];
    _window = 0;
    _bar = _previous = 0;
    _group = 0;
}
- (void)dealloc { [self detach]; }
@end

NSView *primaryToolbarView(NSWindow *window) {
    NSArray *items = [[window toolbar] items];
    if (![items count]) return 0;
    return [(NSToolbarItem *)[items objectAtIndex:0] view];
}
