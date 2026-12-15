// SPDX-License-Identifier: GPL-3.0-or-later
#import "Panels.h"
extern NSString *NSViewBoundsDidChangeNotification;
extern NSString *NSApplicationDidUpdateNotification;
@interface NSNotificationCenter : NSObject
+ (instancetype)defaultCenter;
- (void)addObserver:(id)obj selector:(SEL)action name:(NSString *)name object:(id)sender;
- (void)removeObserver:(id)obj;
- (void)removeObserver:(id)obj name:(NSString *)name object:(id)sender;
@end
@interface NSMutableDictionary : NSObject
- (id)objectForKey:(id)key;
- (void)setObject:(id)object forKey:(id)key;
- (void)removeObjectForKey:(id)key;
- (NSArray *)allKeys;
@end
@interface NSNumber : NSObject
+ (instancetype)numberWithLong:(long)n;
- (long)longValue;
@end
extern void *calloc(unsigned long, unsigned long);
extern void free(void *);
static double larger(double a, double b) { return a > b ? a : b; }

@interface NSEvent : NSObject
- (unsigned long)phase;
- (unsigned long)momentumPhase;
- (double)scrollingDeltaX;
- (double)scrollingDeltaY;
@end
@interface NSObject (ScrollTiming)
- (void)performSelector:(SEL)action withObject:(id)object afterDelay:(double)delay;
+ (void)cancelPreviousPerformRequestsWithTarget:(id)target selector:(SEL)action object:(id)object;
@end

enum { Idle, Tracking, Interacting, Decelerating };
enum { Began = 1, Changed = 4, Ended = 8, Cancelled = 16, MayBegin = 32 };

@implementation DarlingScroll {
    int _axes, _phase;
    _Bool _resizing, _coasting, _wheel;
    CGRect _clipBounds;
    CGSize _documentSize;
    ScrollObserver _observer;
    void (^_positionUpdate)(DarlingScroll *);
    id _lastPosition;
    CGPoint _initialAnchor, _resizeAnchor;
    CGSize _previousTravel;
    _Bool _laidOut;
}
- (void)setInitialAnchor:(CGPoint)initial resizeAnchor:(CGPoint)resize {
    _initialAnchor = initial;
    _resizeAnchor = resize;
}
- (void)setPositionUpdate:(void (^)(DarlingScroll *))update {
    if (!_positionUpdate && update)
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshPosition:)
            name:NSApplicationDidUpdateNotification object:[NSApplication sharedApplication]];
    if (!update) {
        [[NSNotificationCenter defaultCenter] removeObserver:self name:NSApplicationDidUpdateNotification
            object:[NSApplication sharedApplication]];
        _lastPosition = 0;
    }
    _positionUpdate = update;
    [self refreshPosition:0];
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)refreshPosition:(id)sender {
    if (_positionUpdate && [self window] && _phase == Idle) _positionUpdate(self);
}
- (void)applyPosition:(id)request x:(double)x y:(double)y edge:(int)edge {
    NSClipView *clip = [self contentView];
    CGRect visible = [clip bounds];
    if (visible.size.width <= 0 || visible.size.height <= 0) return;
    // A point is a single move. A requested edge also tracks later changes
    // in the size of the document and its viewport.
    if (_lastPosition == request && edge < 0) return;
    CGSize size = [self documentView].frame.size;
    double right = larger(0, size.width - visible.size.width);
    double bottom = larger(0, size.height - visible.size.height);
    if (edge == 0) y = 0;
    if (edge == 1) x = 0;
    if (edge == 2) y = bottom;
    if (edge == 3) x = right;
    CGPoint point = visible.origin;
    if ((_axes & 1) && __builtin_isfinite(x)) point.x = x > right ? right : larger(0, x);
    if ((_axes & 2) && __builtin_isfinite(y)) point.y = y > bottom ? bottom : larger(0, y);
    _lastPosition = request;
    if (point.x == visible.origin.x && point.y == visible.origin.y) return;
    [clip scrollToPoint:point];
    [self reflectScrolledClipView:clip];
}
- (void)setObserver:(ScrollObserver)observer {
    _observer = observer;
    _clipBounds = [[self contentView] bounds];
    _documentSize = [[self documentView] frame].size;
}
- (void)publishPhase:(int)phase {
    int previous = _phase;
    _phase = phase;
    if (!_observer) return;
    CGRect before = _clipBounds, after = [[self contentView] bounds];
    CGSize oldSize = _documentSize, size = [[self documentView] frame].size;
    if (previous == phase && before.origin.x == after.origin.x && before.origin.y == after.origin.y &&
        before.size.width == after.size.width && before.size.height == after.size.height &&
        oldSize.width == size.width && oldSize.height == size.height) return;
    _clipBounds = after;
    _documentSize = size;
    _observer(previous, phase, before, after, oldSize, size);
}
- (void)finishScrolling:(id)sender {
    _coasting = _wheel = 0;
    [self publishPhase:Idle];
}
- (void)deferIdle {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(finishScrolling:) object:0];
    [self performSelector:@selector(finishScrolling:) withObject:0 afterDelay:0.12];
}
- (void)reflectScrolledClipView:(NSClipView *)clip {
    [super reflectScrolledClipView:clip];
    if (!_observer || clip != [self contentView]) return;
    CGPoint offset = [clip bounds].origin;
    if ((_coasting || _wheel) && (offset.x != _clipBounds.origin.x || offset.y != _clipBounds.origin.y)) {
        [self deferIdle];
        if (_coasting) [self publishPhase:Decelerating];
    }
    [self publishPhase:_phase];
}
- (void)scrollWheel:(NSEvent *)event {
    if (!_observer) {
        [super scrollWheel:event];
        return;
    }
    unsigned long phase = [event phase], momentum = [event momentumPhase];
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(finishScrolling:) object:0];
    _wheel = !phase && !momentum;
    _coasting = (phase & Ended) || (momentum & (Began | Changed));
    if (momentum & (Began | Changed)) [self publishPhase:Decelerating];
    else if (phase & MayBegin) [self publishPhase:Tracking];
    else if (_wheel || (phase & (Began | Changed))) {
        if ((phase & Began) && _phase != Tracking) [self publishPhase:Tracking];
        if (_wheel || [event scrollingDeltaX] || [event scrollingDeltaY]) [self publishPhase:Interacting];
    }
    [super scrollWheel:event];
    if ((phase & Cancelled) || (momentum & (Ended | Cancelled))) [self finishScrolling:0];
    else if (_coasting || _wheel) [self deferIdle];
}
- (void)setAxes:(int)axes { _axes = axes; }
- (void)setFrameSize:(CGSize)size {
    // Tiling the clip view in super can reset the visible origin.
    CGPoint origin = [[self contentView] bounds].origin;
    [super setFrameSize:size];
    [self resizeDocumentFrom:origin];
}
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self resizeDocument];
}
- (void)layout {
    [super layout];
    [self resizeDocument];
}
- (void)resizeDocument {
    [self resizeDocumentFrom:[[self contentView] bounds].origin];
}
- (void)resizeDocumentFrom:(CGPoint)previous {
    NSView *doc = [self documentView];
    if (!doc || _resizing) return;
    _resizing = 1;
    NSClipView *clip = [self contentView];
    CGSize visible = [self contentSize];
    CGSize ideal = [doc intrinsicContentSize];
    CGSize size = visible;
    if (_axes & 1) size.width = larger(visible.width, ideal.width);
    if (_axes & 2) size.height = larger(visible.height, ideal.height);
    if (doc.frame.size.width != size.width || doc.frame.size.height != size.height)
        [doc setFrameSize:size];
    [doc layout];
    CGSize viewport = [clip bounds].size;
    if ([self window] && viewport.width > 0 && viewport.height > 0) {
        CGSize travel = { larger(0, size.width - viewport.width), larger(0, size.height - viewport.height) };
        CGPoint anchor = _laidOut ? _resizeAnchor : _initialAnchor;
        CGPoint target = [clip bounds].origin;
        // Keep the requested point fixed relative to the old offset when
        // travel changes. Preserve any scrolling between layout passes.
        if ((_axes & 1) && __builtin_isfinite(anchor.x) && (!_laidOut || travel.width != _previousTravel.width)) {
            double x = _laidOut ? previous.x + anchor.x * (travel.width - _previousTravel.width) : anchor.x * travel.width;
            target.x = x > travel.width ? travel.width : larger(0, x);
        }
        if ((_axes & 2) && __builtin_isfinite(anchor.y) && (!_laidOut || travel.height != _previousTravel.height)) {
            double y = _laidOut ? previous.y + anchor.y * (travel.height - _previousTravel.height) : anchor.y * travel.height;
            target.y = y > travel.height ? travel.height : larger(0, y);
        }
        _previousTravel = travel;
        _laidOut = 1;
        if (target.x != [clip bounds].origin.x || target.y != [clip bounds].origin.y)
            [clip scrollToPoint:target];
    }
    [self reflectScrolledClipView:clip];
    [self refreshPosition:0];
    _resizing = 0;
}
@end

void configureScroll(DarlingScroll *view, NSView *child, int axes, int indicators) {
    [view setAxes:axes];
    [view setHasHorizontalScroller:(indicators & axes & 1) != 0];
    [view setHasVerticalScroller:(indicators & axes & 2) != 0];
    if ([view documentView] != child) [view setDocumentView:child];
    [view resizeDocument];
}

// Keep measured heights across viewport changes. Unvisited rows are estimated
// from measured rows. Only the visible interval owns actual hosting views.
@implementation DarlingRows {
    long _count;
    double _gap, _alignment, _estimate, _maxWidth;
    double *_height;
    RowProvider _provider;
    id _identifiers;
    NSMutableDictionary *_visible;
    __weak NSClipView *_clip;
    _Bool _updating;
}
- (void)setIdentifiers:(id)value { _identifiers = value; }
- (id)identifiers { return _identifiers; }
- (CGRect)frameForRow:(long)index {
    if (index < 0 || index >= _count) return (CGRect){0};
    double y = 0;
    for (long i = 0; i < index; ++i) y += (_height[i] > 0 ? _height[i] : _estimate) + _gap;
    double height = _height[index] > 0 ? _height[index] : _estimate;
    return (CGRect){{0,y},{self.bounds.size.width,height}};
}
- (signed char)isFlipped { return 1; }
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    free(_height);
}
- (void)observeClip {
    NSClipView *clip = [[self enclosingScrollView] contentView];
    if (_clip == clip) return;
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center removeObserver:self];
    _clip = clip;
    if (clip) {
        [clip setPostsBoundsChangedNotifications:1];
        [center addObserver:self selector:@selector(clipChanged:) name:NSViewBoundsDidChangeNotification object:clip];
    }
}
- (void)clipChanged:(id)note { [self refreshRows]; }
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self observeClip];
    [self refreshRows];
}
- (void)viewDidMoveToSuperview {
    [super viewDidMoveToSuperview];
    [self observeClip];
}
- (void)setFrameSize:(CGSize)size {
    [super setFrameSize:size];
    [self refreshRows];
}
- (void)layout {
    [super layout];
    [self observeClip];
    [self refreshRows];
}
- (CGSize)intrinsicContentSize {
    double height = _count > 0 ? (_count - 1) * _gap : 0;
    for (long i = 0; i < _count; ++i) height += _height[i] > 0 ? _height[i] : _estimate;
    return (CGSize){_maxWidth, larger(0, height)};
}
- (void)configure:(long)count gap:(double)gap alignment:(double)alignment provider:(RowProvider)provider {
    // Variadic child references belong to their parent's view graph.
    // Replacing a hosting view's root with a different graph's element
    // invalidates attributes still in use during layout. Release old hosts
    // before installing the next provider, including same-count updates.
    _updating = 1;
    NSArray *keys = [_visible allKeys];
    for (unsigned long j = 0; j < [keys count]; j++)
        [[_visible objectForKey:[keys objectAtIndex:j]] removeFromSuperview];
    _visible = [NSMutableDictionary new];
    free(_height);
    _height = calloc(count, sizeof(double));
    _count = _height ? count : 0;
    _maxWidth = 0;
    if (!_estimate) _estimate = 24;
    _gap = gap;
    _alignment = alignment;
    _provider = provider;
    _updating = 0;
    [self invalidateIntrinsicContentSize];
    [self refreshRows];
}
- (void)refreshRows {
    if (_updating || !_provider || self.bounds.size.width <= 0) return;
    CGRect viewport = _clip ? [self convertRect:_clip.bounds fromView:_clip] : [self visibleRect];
    if (viewport.size.height <= 0) return;
    _updating = 1;
    double top = viewport.origin.y, bottom = top + viewport.size.height;
    CGSize oldSize = self.intrinsicContentSize;
    double y = 0, measured = 0;
    long samples = 0;
    for (long i = 0; i < _count; ++i) {
        double height = _height[i] > 0 ? _height[i] : _estimate;
        NSView *row = [_visible objectForKey:@(i)];
        if (y + height > top && y < bottom) {
            if (!row) {
                row = _provider(i);
                [_visible setObject:row forKey:@(i)];
                [self addSubview:row];
            }
            CGSize ideal = [row intrinsicContentSize];
            if (ideal.height > 0 && __builtin_isfinite(ideal.height)) _height[i] = height = ideal.height;
            if (ideal.width > 0 && __builtin_isfinite(ideal.width)) _maxWidth = larger(_maxWidth, ideal.width);
            double width = self.bounds.size.width;
            if (!_fillWidth && ideal.width > 0 && ideal.width < width) width = ideal.width;
            row.frame = (CGRect){{(self.bounds.size.width - width) * _alignment, y}, {width, height}};
            [row layout];
        } else if (row) {
            [row removeFromSuperview];
            [_visible removeObjectForKey:@(i)];
        }
        if (_height[i] > 0) { measured += _height[i]; samples++; }
        y += height + _gap;
    }
    if (samples) _estimate = measured / samples;
    if (oldSize.height != self.intrinsicContentSize.height || oldSize.width != _maxWidth) {
        [self invalidateIntrinsicContentSize];
        NSScrollView *scroll = [self enclosingScrollView];
        if ([scroll isKindOfClass:[DarlingScroll class]]) [(DarlingScroll *)scroll resizeDocument];
    }
    _updating = 0;
}
@end
void setRows(DarlingRows *rows, long count, double gap, double alignment, RowProvider provider) {
    [rows configure:count gap:gap alignment:alignment provider:provider];
}

@interface NSView (SelectionDrawing)
- (void)setNeedsDisplay:(signed char)value;
@end
@interface NSColor : NSObject
+ (instancetype)selectedControlColor;
- (void)setFill;
@end
extern void NSRectFill(CGRect);

@implementation DarlingSelection {
    _Bool (^_query)(void);
    _Bool _selected;
}
- (NSView *)hitTest:(CGPoint)point { return 0; }
- (signed char)isAccessibilitySelected { return _selected; }
- (void)observeSelection:(_Bool (^)(void))query {
    if (!_query && query)
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshSelection:)
            name:NSApplicationDidUpdateNotification object:[NSApplication sharedApplication]];
    if (!query) [[NSNotificationCenter defaultCenter] removeObserver:self];
    _query = query;
    [self refreshSelection:0];
}
- (void)refreshSelection:(id)sender {
    _Bool selected = _query && _query();
    if (selected == _selected) return;
    _selected = selected;
    [self setNeedsDisplay:1];
}
- (void)drawRect:(CGRect)dirty {
    if (_selected) {
        [[NSColor selectedControlColor] setFill];
        NSRectFill([self bounds]);
    }
}
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
@end
