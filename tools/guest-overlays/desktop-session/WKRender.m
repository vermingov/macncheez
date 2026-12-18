// SPDX-License-Identifier: GPL-3.0-or-later
// Optional renderer for the MacnCheez WKWebView backend protocol. Each
// application uses a private socket to its own WebKitGTK helper.
#import <AppKit/AppKit.h>
#import "WKWebViewBackend.h"
#import <CoreGraphics/CoreGraphics.h>
#include <fcntl.h>
#include <stdio.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>
#include <stdlib.h>

static const NSUInteger limit = 16 * 1024 * 1024;
typedef void (^JSResult)(id, NSError *);

@class MCWebSurface;
@interface MCWebBackend : NSObject <WKWebViewBackend>
- (void)send:(NSDictionary *)message;
- (void)edit:(NSString *)action;
@end

@interface MCWebSurface : NSView
@property(nonatomic, weak) MCWebBackend *owner;
@property(nonatomic, strong) NSImage *image;
- (BOOL)readPixels:(int)fd width:(int)width height:(int)height;
@end

@implementation MCWebSurface {
    CGImageRef _frame;
}
- (void)dealloc {
    if (_frame) CGImageRelease(_frame);
}
- (BOOL)readPixels:(int)fd width:(int)width height:(int)height {
    if (width < 1 || height < 1 || width > 1920 || height > 1200) return NO;
    size_t bytes = width * height * 4;
    NSMutableData *data = [NSMutableData dataWithLength:bytes];
    if (pread(fd, data.mutableBytes, bytes, 0) != (ssize_t)bytes) return NO;
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)data);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGImageRef image = CGImageCreate(width, height, 8, 32, width * 4, space,
        kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst, provider,
        NULL, false, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    CGColorSpaceRelease(space);
    if (!image) return NO;
    if (_frame) CGImageRelease(_frame);
    _frame = image;
    [self setNeedsDisplay:YES];
    return YES;
}
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)isOpaque { return YES; }
- (void)drawRect:(NSRect)dirty {
    if (_frame) {
        CGContextDrawImage((CGContextRef)[[NSGraphicsContext currentContext] graphicsPort],
                           [self bounds], _frame);
        return;
    }
    [[NSColor whiteColor] setFill];
    NSRectFill(dirty);
    [_image drawInRect:[self bounds] fromRect:NSZeroRect operation:NSCompositeCopy fraction:1];
}
- (void)mouse:(NSEvent *)event kind:(NSString *)kind button:(int)button {
    NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    if ([kind isEqual:@"down"]) [[self window] makeFirstResponder:self];
    [_owner send:@{@"op":@"mouse", @"kind":kind, @"button":@(button),
        @"x":@((int)p.x), @"y":@((int)(NSHeight([self bounds])-p.y)),
        @"dy":@([kind isEqual:@"scroll"] ? [event deltaY] : 0)}];
}
- (void)mouseDown:(NSEvent *)e { [self mouse:e kind:@"down" button:1]; }
- (void)mouseUp:(NSEvent *)e { [self mouse:e kind:@"up" button:1]; }
- (void)rightMouseDown:(NSEvent *)e { [self mouse:e kind:@"down" button:3]; }
- (void)rightMouseUp:(NSEvent *)e { [self mouse:e kind:@"up" button:3]; }
- (void)mouseMoved:(NSEvent *)e { [self mouse:e kind:@"move" button:0]; }
- (void)mouseDragged:(NSEvent *)e { [self mouse:e kind:@"move" button:1]; }
- (void)scrollWheel:(NSEvent *)e { [self mouse:e kind:@"scroll" button:0]; }
- (void)selectAll:(id)sender {
    [_owner send:@{@"op":@"selectAll"}];
}
- (void)keyDown:(NSEvent *)e {
    [_owner send:@{@"op":@"key", @"text":[e characters] ?: @"",
        @"code":@([e keyCode]), @"flags":@([e modifierFlags])}];
}
@end

// The page can have DOM focus before a click makes its drawing surface
// the AppKit first responder (for example after keyboard navigation).
void MCWebEdit(WKWebView *web, NSString *action) {
    for (NSView *child in [web subviews]) {
        if ([child isKindOfClass:[MCWebSurface class]]) {
            [[(MCWebSurface *)child owner] edit:action];
            return;
        }
    }
}

static NSError *issue(NSString *text, NSInteger code) {
    return [NSError errorWithDomain:WKErrorDomain code:code
        userInfo:@{NSLocalizedDescriptionKey:text ?: @"The web process stopped"}];
}

static NSString *pageError(id category) {
    // Keep diagnostics suitable for a public window even if the host returns
    // an unexpected message or an older renderer sends a raw network error.
    if ([category isEqual:@"certificate"]) return @"The website’s certificate isn’t trusted";
    if ([category isEqual:@"network"]) return @"Couldn’t connect to the website";
    if ([category isEqual:@"blocked"]) return @"This address is blocked";
    if ([category isEqual:@"format"]) return @"This page format isn’t supported";
    if ([category isEqual:@"process"]) return @"The web process stopped";
    return @"Couldn’t open this page";
}

@implementation MCWebBackend {
    __weak id<WKWebViewBackendClient> _client;
    MCWebSurface *_surface;
    NSTimer *_timer;
    int _fd, _pixels;
    BOOL _framePending;
    unsigned _idleCount;
    NSMutableData *_in, *_out;
    NSMutableDictionary *_scripts;
    NSUInteger _next, _copyRequest;
    NSSize _size;
    NSTimeInterval _nextFrame;
    WKNavigation *_current;
    NSString *_action;
    BOOL _committed, _back, _forward, _closed;
}

- (instancetype)initWithClient:(id<WKWebViewBackendClient>)client
                 configuration:(WKWebViewConfiguration *)configuration {
    if (!(self = [super init])) return nil;
    _client = client;
    _fd = -1;
    _in = [NSMutableData data];
    _out = [NSMutableData data];
    _scripts = [NSMutableDictionary dictionary];
    NSView *view = (NSView *)client;
    _surface = [[MCWebSurface alloc] initWithFrame:[view bounds]];
    _surface.owner = self;
    [_surface setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
    [view addSubview:_surface];
    const char *path = getenv("MACNCHEEZ_WEB_SOCKET");
    struct sockaddr_un addr = {.sun_family=AF_UNIX};
    if (path && strlen(path) < sizeof(addr.sun_path)) {
        strcpy(addr.sun_path, path);
        addr.sun_len = sizeof(addr);
        _fd = socket(AF_UNIX, SOCK_STREAM, 0);
        if (_fd >= 0 && connect(_fd, (struct sockaddr *)&addr, sizeof(addr))) {
            fprintf(stderr, "MacnCheez Web connection failed (%d)\n", errno);
            close(_fd);
            _fd = -1;
        }
    }
    _pixels = -1;
    if (_fd >= 0) {
        char file[sizeof(addr.sun_path) + sizeof(".pixels")];
        snprintf(file, sizeof(file), "%s.pixels", path);
        _pixels = open(file, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    }
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.008 target:self
        selector:@selector(pump:) userInfo:nil repeats:YES];
    return self;
}

- (void)fail:(NSError *)error {
    WKNavigation *nav = _current;
    _current = nil;
    if (!nav) return;
    if (_committed) [_client backendDidFailNavigation:nav error:error];
    else [_client backendDidFailProvisionalNavigation:nav error:error];
}

- (void)invalidate {
    if (_closed) return;
    _closed = YES;
    if (_pixels >= 0) close(_pixels);
    _pixels = -1;
    if (_fd >= 0) close(_fd);
    _fd = -1;
    [_timer invalidate];
    _timer = nil;
    [_surface removeFromSuperview];
    _current = nil;
    NSArray *pending = [_scripts allValues];
    [_scripts removeAllObjects];
    for (JSResult callback in pending) callback(nil, issue(nil, WKErrorWebViewInvalidated));
}

- (void)disconnect {
    if (_pixels >= 0) close(_pixels);
    _pixels = -1;
    if (_fd >= 0) close(_fd);
    _fd = -1;
    [_out setLength:0];
    [_in setLength:0];
    [self fail:issue(@"The web renderer is unavailable", WKErrorWebContentProcessTerminated)];
    NSArray *pending = [_scripts allValues];
    [_scripts removeAllObjects];
    for (JSResult callback in pending) callback(nil, issue(nil, WKErrorWebContentProcessTerminated));
}

- (void)send:(NSDictionary *)message {
    if (_fd < 0) return;
    if (![message[@"op"] isEqual:@"frame"]) {
        _idleCount = 0;
        _nextFrame = 0;
    }
    NSData *encoded = [NSJSONSerialization dataWithJSONObject:message options:0 error:NULL];
    if (!encoded || _out.length + encoded.length + 4 > limit) { [self disconnect]; return; }
    uint32_t n = __builtin_bswap32((uint32_t)encoded.length);
    [_out appendBytes:&n length:4];
    [_out appendData:encoded];
}

- (void)edit:(NSString *)action {
    if ([action isEqual:@"paste"]) {
        // Only consult the guest pasteboard on an explicit user gesture.
        _copyRequest = 0;
        NSString *text = [[NSPasteboard generalPasteboard] stringForType:NSStringPboardType];
        if (text.length && [text lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 2 * 1024 * 1024)
            [self send:@{@"op":action, @"text":text}];
    } else if ([action isEqual:@"selectAll"]) {
        [_surface selectAll:nil];
    } else {
        _copyRequest = ++_next;
        [self send:@{@"op":action, @"id":@(_copyRequest)}];
    }
}

- (void)sizeView {
    NSSize size = [_surface bounds].size;
    if (NSEqualSizes(size, _size)) return;
    _size = size;
    [self send:@{@"op":@"resize", @"width":@((int)size.width), @"height":@((int)size.height)}];
}

- (WKNavigation *)history:(NSString *)operation {
    _action = operation;
    NSURL *url = [(WKWebView *)_client URL] ?: [NSURL URLWithString:@"about:blank"];
    return [[WKNavigation alloc] initWithRequest:[NSURLRequest requestWithURL:url]];
}

- (WKNavigation *)goBack { return _back ? [self history:@"back"] : nil; }
- (WKNavigation *)goForward { return _forward ? [self history:@"forward"] : nil; }
- (WKNavigation *)reload { return [self history:@"reload"]; }
- (void)stopLoading {
    _current = nil;
    [self send:@{@"op":@"stop"}];
}
- (void)startNavigation:(WKNavigation *)navigation {
    if (_current) [self fail:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil]];
    _current = navigation;
    _committed = NO;
    [self sizeView];
    NSString *url = navigation.request.URL.absoluteString ?: @"about:blank";
    if (_action) {
        [self send:@{@"op":_action}];
        _action = nil;
    } else if (navigation.contentData) {
        NSString *html = [[NSString alloc] initWithData:navigation.contentData encoding:NSUTF8StringEncoding];
        if (!html || ![navigation.contentMIMEType isEqual:@"text/html"]) {
            [self fail:issue(@"Only UTF-8 HTML data is supported.", WKErrorUnknown)];
            return;
        }
        [self send:@{@"op":@"html", @"url":url, @"html":html}];
    } else if ((!navigation.request.HTTPMethod || [navigation.request.HTTPMethod isEqual:@"GET"]) &&
               !navigation.request.HTTPBody && !navigation.request.HTTPBodyStream) {
        [self send:@{@"op":@"load", @"url":url}];
    } else {
        [self fail:issue(@"This request method is unsupported.", WKErrorUnknown)];
    }
}

- (void)evaluateJavaScript:(NSString *)script completionHandler:(JSResult)completion {
    NSNumber *key = @(++_next);
    if (completion) [_scripts setObject:[completion copy] forKey:key];
    [self send:@{@"op":@"eval", @"script":script, @"id":key}];
}

- (void)receive:(NSData *)data {
    if (data.length >= 8 && !memcmp(data.bytes, "\x89PNG\r\n\x1a\n", 8)) {
        _surface.image = [[NSImage alloc] initWithData:data];
        [_surface setNeedsDisplay:YES];
        return;
    }
    NSDictionary *m = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    if (![m isKindOfClass:[NSDictionary class]]) { [self disconnect]; return; }
    NSString *event = m[@"event"];
    if ([event isEqual:@"idle"] || [event isEqual:@"pixels"]) {
        if (!_framePending) return;
        _framePending = NO;
        if ([event isEqual:@"idle"]) {
            ++_idleCount;
        } else {
            _idleCount = 0;
            if (![_surface readPixels:_pixels width:[m[@"width"] intValue]
                                        height:[m[@"height"] intValue]]) [self disconnect];
        }
        return;
    }
    if ([event isEqual:@"clipboard"]) {
        if (!_copyRequest || ![m[@"id"] isEqual:@(_copyRequest)]) return;
        _copyRequest = 0;
        NSString *text = m[@"text"];
        if (![text isKindOfClass:[NSString class]] || !text.length) return;
        NSPasteboard *board = [NSPasteboard generalPasteboard];
        [board declareTypes:@[NSStringPboardType] owner:nil];
        [board setString:text forType:NSStringPboardType];
        return;
    }
    if ([event isEqual:@"download"]) {
        [[NSNotificationCenter defaultCenter] postNotificationName:@"MCWebDownload"
            object:_client userInfo:m];
        return;
    }
    if ([event isEqual:@"eval"]) {
        JSResult callback = _scripts[m[@"id"]];
        if (callback) {
            [_scripts removeObjectForKey:m[@"id"]];
            callback(m[@"value"], m[@"error"] ? issue(m[@"error"], WKErrorJavaScriptExceptionOccurred) : nil);
        }
        return;
    }
    NSURL *url = [NSURL URLWithString:m[@"url"] ?: @"about:blank"];
    if (!_current && [event isEqual:@"start"] && url) {
        _current = [[WKNavigation alloc] initWithRequest:[NSURLRequest requestWithURL:url]];
        _committed = NO;
    }
    if ([event isEqual:@"start"] && _current) [_client backendDidStartProvisionalNavigation:_current];
    if ([event isEqual:@"commit"] && _current) {
        _committed = YES;
        [_client backendDidCommitNavigation:_current URL:url];
    }
    if (m[@"title"]) [_client backendDidChangeTitle:m[@"title"]];
    if (m[@"progress"]) [_client backendDidChangeEstimatedProgress:[m[@"progress"] doubleValue]];
    if (m[@"back"]) {
        _back = [m[@"back"] boolValue];
        _forward = [m[@"forward"] boolValue];
        [_client backendDidChangeCanGoBack:_back canGoForward:_forward];
    }
    if ([event isEqual:@"finish"] && _current) {
        WKNavigation *completed = _current;
        _current = nil;
        [_client backendDidFinishNavigation:completed];
    } else if ([event isEqual:@"error"]) {
        [self fail:issue(pageError(m[@"error"]), WKErrorUnknown)];
    }
}

- (void)pump:(NSTimer *)timer {
    if (_fd < 0) {
        if (_current || _scripts.count) [self disconnect];
        return;
    }
    [self sizeView];
    for (int i = 0; i < 32; ++i) {
        char buf[32768];
        ssize_t n = recv(_fd, buf, sizeof(buf), MSG_DONTWAIT);
        if (n < 0 && (errno == EAGAIN || errno == EINTR)) break;
        if (n <= 0) { [self disconnect]; return; }
        [_in appendBytes:buf length:n];
    }
    while (_in.length >= 4) {
        uint32_t count;
        memcpy(&count, _in.bytes, sizeof(count));
        count = __builtin_bswap32(count);
        if (!count || count > limit) { [self disconnect]; return; }
        if (_in.length - 4 < count) break;
        NSData *data = [_in subdataWithRange:NSMakeRange(4, count)];
        [_in replaceBytesInRange:NSMakeRange(0, 4+count) withBytes:NULL length:0];
        [self receive:data];
    }
    if (_fd < 0) return;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (!_framePending && now >= _nextFrame && [_surface window].isVisible && ![_surface isHiddenOrHasHiddenAncestor]) {
        _framePending = _pixels >= 0;
        [self send:@{@"op":@"frame", @"raw":@(_framePending)}];
        _nextFrame = now + (_pixels < 0 ? 0.12 : (_idleCount >= 5 ? 0.06 : 0.015));
    }
    if (_out.length) {
        ssize_t sent = send(_fd, _out.bytes, _out.length, MSG_DONTWAIT | MSG_NOSIGNAL);
        if (sent > 0) [_out replaceBytesInRange:NSMakeRange(0, sent) withBytes:NULL length:0];
        else if (errno != EAGAIN && errno != EINTR) { [self disconnect]; return; }
    }
}
@end

void MCWebRegister(void) {
    [WKWebView _setBackendClass:[MCWebBackend class]];
}
