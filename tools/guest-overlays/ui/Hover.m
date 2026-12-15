// SPDX-License-Identifier: GPL-3.0-or-later
#import "Panels.h"

extern id objc_getAssociatedObject(id, const void *);
extern void objc_setAssociatedObject(id, const void *, id, unsigned long);
@interface NSEvent : NSObject
- (CGPoint)locationInWindow;
@end

// Multiple hover regions share the window's moved-event delivery setting.
@interface DarlingMoveRequests : NSObject {
@public
    long count;
    signed char previous;
}
@end
@implementation DarlingMoveRequests
@end
static char requestsKey;
static void requestMovement(NSWindow *window, _Bool enabled) {
    if (!window) return;
    DarlingMoveRequests *requests = objc_getAssociatedObject(window, &requestsKey);
    if (enabled) {
        if (!requests) {
            requests = [DarlingMoveRequests new];
            requests->previous = [window acceptsMouseMovedEvents];
            objc_setAssociatedObject(window, &requestsKey, requests, 1);
            [window setAcceptsMouseMovedEvents:1];
        }
        requests->count++;
    } else if (requests && --requests->count == 0) {
        [window setAcceptsMouseMovedEvents:requests->previous];
        objc_setAssociatedObject(window, &requestsKey, 0, 1);
    }
}

// Cocotron retains an area's owner. Use a separate owner with a weak
// reference to the view so discarding the view releases all callbacks.
@interface DarlingTrackingSurface (Tracking)
- (void)updateInside:(_Bool)inside event:(NSEvent *)event;
@end
@interface DarlingHoverOwner : NSObject
@property(weak) DarlingTrackingSurface *surface;
@end
@implementation DarlingHoverOwner
- (void)mouseEntered:(NSEvent *)event { [self.surface updateInside:1 event:event]; }
- (void)mouseMoved:(NSEvent *)event { [self.surface updateInside:1 event:event]; }
- (void)mouseExited:(NSEvent *)event { [self.surface updateInside:0 event:event]; }
@end

@implementation DarlingTrackingSurface {
    NSCursor *_cursor;
    NSTrackingArea *_area;
    HoverUpdate _update;
    __weak NSWindow *_delivery;
    _Bool _moves, _inside;
    CGPoint _last;
}
- (signed char)isFlipped { return 1; }
- (NSView *)hitTest:(CGPoint)point { return 0; }
- (void)resetCursorRects {
    [super resetCursorRects];
    if (_cursor) [self addCursorRect:[self visibleRect] cursor:_cursor];
}
- (void)setCursor:(NSCursor *)cursor {
    if (cursor == _cursor) return;
    _cursor = cursor;
    [[self window] invalidateCursorRectsForView:self];
}
- (void)updateDelivery {
    NSWindow *window = _moves && _area ? [self window] : 0;
    if (_delivery == window) return;
    requestMovement(_delivery, 0);
    _delivery = window;
    requestMovement(window, 1);
}
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self updateDelivery];
    if (![self window] && _inside) {
        _inside = 0;
        if (_update) _update(0, _last);
    }
}
- (void)dealloc { requestMovement(_delivery, 0); }
- (void)trackMovement:(_Bool)moves update:(HoverUpdate)update {
    _update = update;
    if (moves == _moves && !!update == !!_area) return;
    if (_area) [self removeTrackingArea:_area];
    _area = 0;
    _moves = moves;
    if (update) {
        DarlingHoverOwner *owner = [DarlingHoverOwner new];
        owner.surface = self;
        enum { EnterExit = 1, Moved = 2, InActiveApp = 64, VisibleRect = 512 };
        _area = [[NSTrackingArea alloc] initWithRect:[self bounds]
            options:EnterExit | InActiveApp | VisibleRect | (moves ? Moved : 0)
            owner:owner userInfo:0];
        [self addTrackingArea:_area];
    } else {
        _inside = 0;
    }
    [self updateDelivery];
}
- (void)updateInside:(_Bool)inside event:(NSEvent *)event {
    if (!_update) return;
    // The pinned AppKit also sends moved events to areas outside the point.
    CGPoint point = [event locationInWindow];
    CGPoint local = [self convertPoint:point fromView:0];
    CGRect rect = [self visibleRect];
    inside = inside && local.x >= rect.origin.x && local.y >= rect.origin.y &&
        local.x < rect.origin.x + rect.size.width && local.y < rect.origin.y + rect.size.height;
    if (inside == _inside && (!inside || !_moves || (_last.x == point.x && _last.y == point.y))) return;
    _inside = inside;
    _last = point;
    _update(inside, point);
}
@end

CGPoint hoverPosition(NSView *view, CGPoint windowPoint, NSView *origin, _Bool global) {
    if (global) origin = [[view window] contentView];
    if (!origin || [origin window] != [view window]) origin = view;
    CGPoint position = [origin convertPoint:windowPoint fromView:0];
    CGRect bounds = [origin bounds];
    position.x -= bounds.origin.x;
    position.y -= bounds.origin.y;
    if (![origin isFlipped]) position.y = bounds.size.height - position.y;
    return position;
}
