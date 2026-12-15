// SPDX-License-Identifier: GPL-3.0-or-later
#import "InsertionIndicator.h"

extern void NSRectFill(NSRect rect);
@interface NSTimer : NSObject
+ (instancetype)scheduledTimerWithTimeInterval:(double)seconds target:(id)target
                                     selector:(SEL)selector userInfo:(id)info repeats:(BOOL)repeat;
- (void)invalidate;
@end

@implementation NSTextInsertionIndicator {
    NSTimer *_timer;
    BOOL _off;
}
@synthesize color = _color, displayMode = _displayMode;

- (instancetype)initWithFrame:(NSRect)frame {
    if ((self = [super initWithFrame:frame]))
        _automaticModeOptions = NSTextInsertionIndicatorAutomaticModeOptionsShowEffectsView;
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super initWithCoder:coder]))
        _automaticModeOptions = NSTextInsertionIndicatorAutomaticModeOptionsShowEffectsView;
    return self;
}

- (void)blink:(NSTimer *)timer {
    if (timer != _timer)
        return;
    _off = !_off;
    [self setNeedsDisplay:1];
}

- (void)restartBlinking {
    [_timer invalidate];
    _timer = 0;
    _off = 0;
    if (_displayMode == NSTextInsertionIndicatorDisplayModeAutomatic && self.window) {
        _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self
                                               selector:@selector(blink:) userInfo:0 repeats:1];
    }
    [self setNeedsDisplay:1];
}

- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow];
    [self restartBlinking];
}

- (void)setFrameOrigin:(NSPoint)origin {
    [super setFrameOrigin:origin];
    [self restartBlinking];
}

- (void)setFrameSize:(NSSize)size {
    [super setFrameSize:size];
    [self restartBlinking];
}

- (void)setDisplayMode:(NSTextInsertionIndicatorDisplayMode)mode {
    _displayMode = mode;
    [self restartBlinking];
}

- (NSColor *)color {
    if (_color)
        return _color;
    if ([NSColor respondsToSelector:@selector(textInsertionPointColor)])
        return [NSColor textInsertionPointColor];
    return [NSColor textColor];
}

- (void)setColor:(NSColor *)color {
    _color = [color copy];
    [self setNeedsDisplay:1];
}

- (void)fillInsertionRect:(NSRect)rect {
    [self.color setFill];
    NSRectFill(rect);
}

- (void)drawRect:(NSRect)dirty {
    if (_displayMode == NSTextInsertionIndicatorDisplayModeHidden || _off)
        return;
    NSRect rect = self.bounds;
    if (rect.size.width <= 0 || rect.size.height <= 0)
        return;
    double width = rect.size.width < 2 ? rect.size.width : 2;
    rect.origin.x += (rect.size.width - width) / 2;
    rect.size.width = width;
    [self fillInsertionRect:rect];
}
@end
