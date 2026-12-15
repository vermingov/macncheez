// SPDX-License-Identifier: GPL-3.0-or-later
#import "Panels.h"
extern int pthread_main_np(void);
extern char _dispatch_main_q;
extern void dispatch_async(void *, MenuAction);

@interface DarlingActionItem : NSMenuItem
@property(copy) MenuAction handler;
@end
@implementation DarlingActionItem
- (void)runCommand:(id)sender { self.handler(); }
@end

NSMenu *createSubmenu(NSString *title) {
    NSMenu *menu = [[NSMenu alloc] initWithTitle:title];
    [menu setAutoenablesItems:0];
    return menu;
}
static NSMenuItem *plainItem(NSString *name) {
    return [[NSMenuItem alloc] initWithTitle:name action:0 keyEquivalent:@""];
}
void addMenuButton(NSMenu *menu, NSString *name, MenuAction action) {
    DarlingActionItem *item = [[DarlingActionItem alloc] initWithTitle:name
        action:@selector(runCommand:) keyEquivalent:@""];
    item.handler = action;
    [item setTarget:item];
    [menu addItem:item];
}
void addMenuText(NSMenu *menu, NSString *text) {
    NSMenuItem *item = plainItem(text);
    [item setEnabled:0];
    [menu addItem:item];
}
void addMenuChild(NSMenu *menu, NSString *title, NSMenu *child) {
    NSMenuItem *item = plainItem(title);
    [item setSubmenu:child];
    [menu addItem:item];
}
void addMenuView(NSMenu *menu, NSView *view) {
    NSMenuItem *item = plainItem(@"");
    [view setFrameSize:[view intrinsicContentSize]];
    [item setView:view];
    [menu addItem:item];
}
void addMenuLine(NSMenu *menu) { [menu addItem:[NSMenuItem separatorItem]]; }

void performMenuUpdate(MenuAction action) {
    if (pthread_main_np()) action();
    else dispatch_async(&_dispatch_main_q, action);
}
static void detach(NSMenu *menu, NSMenuItem *item) {
    if (item && [menu indexOfItem:item] >= 0) [menu removeItem:item];
}
@implementation DarlingMenuRegistration {
    __weak NSMenu *_parent;
    NSMenuItem *_item;
}
- (instancetype)init { return [super init]; }
- (void)remove {
    detach(_parent, _item);
    _parent = 0;
    _item = 0;
}
- (void)dealloc {
    NSMenu *menu = _parent;
    NSMenuItem *item = _item;
    if (!item || !menu) return;
    performMenuUpdate(^{ detach(menu, item); });
}
- (void)installTitle:(NSString *)title menu:(NSMenu *)menu {
    NSApplication *application = [NSApplication sharedApplication];
    NSMenu *main = [application mainMenu];
    if (!main) {
        main = [[NSMenu alloc] initWithTitle:@""];
        [application setMainMenu:main];
    }
    if (main == _parent && _item && [main indexOfItem:_item] >= 0) {
        [_item setSubmenu:menu];
        return;
    }
    detach(_parent, _item);
    _parent = main;
    _item = plainItem(title);
    [_item setSubmenu:menu];
    // Insert after the View group, retaining declaration order, and leave
    // the application's existing Window and Help menus at the end.
    long index = [main indexOfItemWithTitle:@"Window"];
    if (index < 0) index = [main indexOfItemWithTitle:@"Help"];
    if (index < 0) index = [main numberOfItems];
    [main insertItem:_item atIndex:index];
}
@end
void installCommand(DarlingMenuRegistration *registration, NSString *name, NSMenu *menu) {
    [registration installTitle:name menu:menu];
}
void configurePopup(NSPopUpButton *button, NSString *name, NSMenu *menu) {
    [menu insertItem:plainItem(name) atIndex:0];
    [button setMenu:menu];
}

extern NSString *NSApplicationDidUpdateNotification;
@interface NSNotificationCenter : NSObject
+ (instancetype)defaultCenter;
- (void)addObserver:(id)obj selector:(SEL)action name:(NSString *)name object:(id)sender;
- (void)removeObserver:(id)obj;
@end

@implementation DarlingStatusRegistration {
    NSStatusItem *_item;
    NSString *_title;
    NSMenu *_menu;
    _Bool (^_inserted)(void);
}
- (instancetype)init { return [super init]; }
- (NSStatusItem *)item { return _item; }
- (void)detach {
    if (!_item) return;
    [[NSStatusBar systemStatusBar] removeStatusItem:_item];
    _item = 0;
}
- (void)refresh:(id)notification {
    if (!_inserted || !_inserted()) {
        [self detach];
        return;
    }
    if (!_item) {
        _item = [[NSStatusBar systemStatusBar] statusItemWithLength:-1.0];
        [_item setTitle:_title];
        [_item setMenu:_menu];
    }
}
- (void)installTitle:(NSString *)title menu:(NSMenu *)menu inserted:(_Bool (^)(void))inserted {
    if (!_inserted) {
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh:)
            name:NSApplicationDidUpdateNotification object:[NSApplication sharedApplication]];
    }
    _title = title;
    _menu = menu;
    _inserted = inserted;
    [_item setTitle:title];
    [_item setMenu:menu];
    [self refresh:0];
}
- (void)remove {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self detach];
    _inserted = 0;
    _menu = 0;
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    NSStatusItem *item = _item;
    if (item) performMenuUpdate(^{ [[NSStatusBar systemStatusBar] removeStatusItem:item]; });
}
@end
void configureStatus(DarlingStatusRegistration *registration, NSString *name, NSMenu *menu,
                     _Bool (^inserted)(void)) {
    [registration installTitle:name menu:menu inserted:inserted];
}
