// SPDX-License-Identifier: GPL-3.0-or-later
#import "Panels.h"
extern NSString *NSApplicationDidUpdateNotification;
@interface NSNotificationCenter : NSObject
+ (instancetype)defaultCenter;
- (void)addObserver:(id)obj selector:(SEL)action name:(NSString *)name object:(id)sender;
- (void)removeObserver:(id)obj;
@end
@interface NSObject (Scheduling)
- (void)performSelector:(SEL)selector withObject:(id)object afterDelay:(double)seconds;
@end
@interface NSWindow (PresentationSetup)
- (void)setContentView:(NSView *)content;
- (void)setReleasedWhenClosed:(signed char)value;
- (void)beginSheet:(NSWindow *)sheet completionHandler:(void (^)(long))handler;
@end

// Hosting another view while the parent graph is still being built can
// reenter layout. Coalesce changes until the run loop regains control.
@implementation DarlingPresentationAnchor {
    PresentationUpdate _update;
    _Bool _pending;
    _Bool _changed;
}
- (NSView *)hitTest:(CGPoint)point { return 0; }
- (void)configure:(PresentationUpdate)update {
    if (!_update && update)
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh:)
            name:NSApplicationDidUpdateNotification object:[NSApplication sharedApplication]];
    if (!update) [[NSNotificationCenter defaultCenter] removeObserver:self];
    _update = update;
    _changed = 1;
    [self refresh:0];
}
- (void)refresh:(id)sender {
    if (!_update || _pending) return;
    _pending = 1;
    [self performSelector:@selector(reconcile:) withObject:0 afterDelay:0];
}
- (void)reconcile:(id)sender {
    _Bool changed = _changed;
    _changed = _pending = 0;
    if (_update) _update([self window], changed);
}
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self refresh:0];
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
@end

NSWindow *createSheet(NSView *host) {
    CGSize size = [host intrinsicContentSize];
    if (!(size.width > 0 && size.width < 1e6)) size.width = 400;
    if (!(size.height > 0 && size.height < 1e6)) size.height = 240;
    NSWindow *sheet = [[NSWindow alloc] initWithContentRect:(CGRect){{0,0}, size}
        styleMask:64 backing:2 defer:0];
    [sheet setReleasedWhenClosed:0];
    [sheet setContentView:host];
    return sheet;
}
void showSheet(NSWindow *parent, NSWindow *sheet, void (^completion)(void)) {
    [parent beginSheet:sheet completionHandler:^(long result) { completion(); }];
}

@interface NSWindow (SceneSetup)
- (void)makeKeyAndOrderFront:(id)sender;
- (void)center;
@end
@interface DarlingSceneWindow : NSWindow
@property(copy) void (^closed)(void);
@end
@implementation DarlingSceneWindow
- (void)close {
    void (^completion)(void) = self.closed;
    self.closed = 0;
    [super close];
    if (completion) completion();
}
@end

static double dimension(double preferred, double intrinsic, double fallback) {
    if (preferred > 0 && preferred < 65536) return preferred;
    if (intrinsic > 0 && intrinsic < 65536) return intrinsic;
    return fallback;
}
NSWindow *createSceneWindow(NSView *view, CGSize preferred) {
    CGSize intrinsic = [view intrinsicContentSize];
    CGSize size = { dimension(preferred.width, intrinsic.width, 500),
                    dimension(preferred.height, intrinsic.height, 300) };
    // Titled, closable, miniaturizable and resizable.
    NSWindow *window = [[DarlingSceneWindow alloc] initWithContentRect:(CGRect){{0,0}, size}
                                                            styleMask:15 backing:2 defer:0];
    [window setReleasedWhenClosed:0];
    [window setContentView:view];
    [window center];
    return window;
}
void showSceneWindow(NSWindow *window, void (^closed)(void)) {
    ((DarlingSceneWindow *)window).closed = closed;
    raiseSceneWindow(window);
}
void raiseSceneWindow(NSWindow *window) {
    [window makeKeyAndOrderFront:0];
}

@interface NSViewController : NSObject
- (void)setView:(NSView *)view;
@end
@interface NSPopover (PresentationSetup)
- (void)setContentViewController:(NSViewController *)controller;
- (void)setBehavior:(long)behavior;
- (void)setContentSize:(CGSize)size;
- (void)showRelativeToRect:(CGRect)rect ofView:(NSView *)view preferredEdge:(unsigned long)edge;
@end
@interface NSWindow (PanelMovement)
- (void)setMovableByWindowBackground:(signed char)value;
@end
@implementation DarlingPopover {
    NSViewController *_controller;
}
- (void)showContent:(NSView *)content anchor:(NSView *)anchor rect:(CGRect)rect
          arrowEdge:(long)edge detachable:(_Bool)detachable {
    if (![anchor window]) return;
    if (!_controller) {
        _controller = [NSViewController new];
        [_controller setView:content];
        [self setContentViewController:_controller];
        [self setBehavior:1];
    }
    CGSize intrinsic = [content intrinsicContentSize];
    CGSize size = { dimension(0, intrinsic.width, 240), dimension(0, intrinsic.height, 160) };
    [self setContentSize:size];
    // SwiftUI specifies the arrow side. AppKit specifies the opposite
    // side of the anchor in the positioning view's coordinate system.
    signed char flipped = [anchor isFlipped];
    unsigned long side;
    switch (edge) {
        case 0: side = flipped ? 3 : 1; break;
        case 1: side = 2; break;
        case 2: side = flipped ? 1 : 3; break;
        default: side = 0; break;
    }
    if (!flipped) rect.origin.y = anchor.bounds.size.height - rect.origin.y - rect.size.height;
    [self showRelativeToRect:rect ofView:anchor preferredEdge:side];
    [[content window] setMovableByWindowBackground:detachable];
    [content layout];
}
@end
