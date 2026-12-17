// SPDX-License-Identifier: GPL-3.0-or-later
// Quick Look menu integration used by WebKit's immediate actions.
// The delegate selectors and style values follow the open WebKit declarations
// in Source/WebCore/PAL/pal/spi/mac/QuickLookMacSPI.h.
#import <QuickLookUI/QLPreviewPanel.h>

@protocol QLPreviewMenuItemDelegate <NSObject>
@optional
- (NSView *)menuItem:(NSMenuItem *)item viewAtScreenPoint:(NSPoint)point;
- (id<QLPreviewItem>)menuItem:(NSMenuItem *)item previewItemAtPoint:(NSPoint)point;
- (void)menuItemDidClose:(NSMenuItem *)item;
@end

@interface QLPreviewMenuItem : NSMenuItem <QLPreviewPanelDataSource> {
    id<QLPreviewMenuItemDelegate> _previewDelegate;
    NSInteger _previewStyle;
    id<QLPreviewItem> _item;
}
@property(assign) id<QLPreviewMenuItemDelegate> delegate;
@property NSInteger previewStyle;
- (void)close;
@end

@implementation QLPreviewMenuItem
@synthesize delegate = _previewDelegate;
@synthesize previewStyle = _previewStyle;

- (instancetype)init {
    self = [super initWithTitle:NSLocalizedString(@"Quick Look", nil)
                         action:@selector(showPreview:) keyEquivalent:@""];
    if (self)
        [self setTarget:self];
    return self;
}

- (void)dealloc {
    _previewDelegate = nil;
    [self detachPreview];
    [super dealloc];
}

- (void)showPreview:(id)sender {
    id<QLPreviewMenuItemDelegate> delegate = _previewDelegate;
    if (![delegate respondsToSelector:@selector(menuItem:previewItemAtPoint:)])
        return;
    NSPoint point = [NSEvent mouseLocation];
    if ([delegate respondsToSelector:@selector(menuItem:viewAtScreenPoint:)]) {
        NSView *view = [delegate menuItem:self viewAtScreenPoint:point];
        if (view.window)
            point = [view convertPoint:[view.window convertPointFromScreen:point] fromView:nil];
    }
    id<QLPreviewItem> item = [delegate menuItem:self previewItemAtPoint:point];
    if (!item)
        return;

    [item retain];
    [_item release];
    _item = item;
    // The existing Quick Look renderer presents both styles in its shared panel.
    QLPreviewPanel *panel = [QLPreviewPanel sharedPreviewPanel];
    [panel setReleasedWhenClosed:NO];
    panel.dataSource = self;
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSWindowWillCloseNotification object:panel];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(panelClosed:)
                                                name:NSWindowWillCloseNotification object:panel];
    [panel makeKeyAndOrderFront:nil];
}

- (NSInteger)numberOfPreviewItemsInPreviewPanel:(QLPreviewPanel *)panel {
    return _item ? 1 : 0;
}

- (id<QLPreviewItem>)previewPanel:(QLPreviewPanel *)panel previewItemAtIndex:(NSInteger)index {
    return index == 0 ? _item : nil;
}

- (void)detachPreview {
    if (!_item)
        return;
    QLPreviewPanel *panel = [QLPreviewPanel sharedPreviewPanel];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSWindowWillCloseNotification object:panel];
    if (panel.dataSource == self)
        panel.dataSource = nil;
    [_item release];
    _item = nil;
}

- (void)panelClosed:(NSNotification *)notification {
    if (!_item)
        return;
    [self detachPreview];
    if ([_previewDelegate respondsToSelector:@selector(menuItemDidClose:)])
        [_previewDelegate menuItemDidClose:self];
}

- (void)close {
    if (!_item)
        return;
    QLPreviewPanel *panel = [QLPreviewPanel sharedPreviewPanel];
    if (panel.dataSource == self)
        [panel orderOut:nil];
    [self panelClosed:nil];
}
@end

@implementation NSMenuItem (QuickLookMenu)
+ (NSMenuItem *)standardQuickLookMenuItem {
    return [[[QLPreviewMenuItem alloc] init] autorelease];
}
@end
