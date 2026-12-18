// SPDX-License-Identifier: GPL-3.0-or-later
// Runs only inside check-guest's disposable prefix and private compositor.
#import <Foundation/Foundation.h>
#include <stdio.h>
#include <string.h>
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
- (void)finishLaunching;
- (id)nextEventMatchingMask:(NSUInteger)mask untilDate:(NSDate *)date
                     inMode:(NSString *)mode dequeue:(BOOL)dequeue;
- (void)sendEvent:(id)event;
@end
@interface NSWindow : NSObject
- (instancetype)initWithContentRect:(NSRect)rect
                          styleMask:(unsigned long)mask
                            backing:(unsigned long)store
                              defer:(_Bool)defer;
- (void)setTitle:(NSString *)title;
- (void)setContentView:(id)view;
- (BOOL)makeFirstResponder:(id)responder;
- (void)makeKeyAndOrderFront:(id)sender;
@end
@interface WKWebView : NSObject
- (instancetype)initWithFrame:(NSRect)rect configuration:(id)config;
- (void)setNavigationDelegate:(id)delegate;
- (id)loadRequest:(NSURLRequest *)request;
- (void)evaluateJavaScript:(NSString *)js completionHandler:(void (^)(id, NSError *))cb;
@end
@interface WKWebViewConfiguration : NSObject
@end
static int done, loaded, checking;
@interface Delegate : NSObject
@end
@implementation Delegate
- (void)webView:(WKWebView *)v didFinishNavigation:(id)nav {
    loaded = 1;
}
- (void)webView:(WKWebView *)v didFailProvisionalNavigation:(id)nav withError:(NSError *)error {
    fprintf(stderr, "failed %s %ld\n", error.domain.UTF8String, (long)error.code);
    done = -1;
}
- (void)webViewWebContentProcessDidTerminate:(id)v {
    fprintf(stderr, "content process terminated\n");
    done = -1;
}
@end
int main(int argc, char **argv) {
    BOOL pointer = argc == 2 && !strcmp(argv[1], "--pointer");
    BOOL input = pointer || (argc == 2 && !strcmp(argv[1], "--input"));
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        NSRect rect = NSMakeRect(0, 0, 480, 320);
        NSWindow *win = [[NSWindow alloc] initWithContentRect:rect styleMask:9 backing:2 defer:0];
        [win setTitle:@"MacnCheez"];
        [app finishLaunching];
        [win makeKeyAndOrderFront:nil];
        WKWebView *view = [[WKWebView alloc] initWithFrame:rect configuration:[WKWebViewConfiguration new]];
        __attribute__((objc_precise_lifetime)) Delegate *d = [Delegate new];
        [view setNavigationDelegate:d];
        [win setContentView:view];
        if (input && ![win makeFirstResponder:view]) return 4;
        NSURL *file = [NSURL fileURLWithPath:@"/tmp/index.html"];
        NSURL *script = [NSURL fileURLWithPath:@"/tmp/app.js"];
        // A disabled media backend must reject unsupported playback without
        // a synchronous TypeError or claiming that any codec is available.
        NSString *scriptText =
            @"const video = document.createElement('video');"
             "const audio = document.createElementNS('http://www.w3.org/1999/xhtml', 'audio');"
             "const invalid = 'data:application/octet-stream;base64,AAAA';"
             "video.src = audio.src = invalid;"
             "async function unsupported(node) {"
             "  node.pause();"
             "  if (!node.paused || node.canPlayType('invalid/x-test')) return false;"
             "  const events = [];"
             "  node.addEventListener('loadstart', () => events.push('loadstart'));"
             "  node.addEventListener('error', () => events.push('error'));"
             "  const promise = node.play();"
             "  return promise.catch(e => e.name === 'NotSupportedError' && node.error.code === 4 &&"
             "    node.networkState === 3 && events.join(',') === 'loadstart,error');"
             "}"
             "Promise.all([unsupported(video), unsupported(audio)]).then(results => {"
             "  if (results.every(value => value === true) && !('play' in document.createElement('div'))) {"
             "    const box = document.createElement('div');"
             "    box.style.cssText = 'position:fixed;inset:0;background:linear-gradient(to bottom,"
             "#ed124e 0% 25%,#18c058 25% 75%,#1062a9 75%);opacity:0';"
             "    document.documentElement.append(box);"
             "    let calls = 0;"
             "    requestAnimationFrame(first => {"
             "      cancelAnimationFrame(cancelled);"
             "      ++calls;"
             "      requestAnimationFrame(async second => {"
             "        const fade = box.animate([{opacity:0},{opacity:1}], {duration:350,fill:'forwards'});"
             "        await fade.finished;"
             "        if (calls === 1 && second >= first && getComputedStyle(box).opacity === '1')"
             "          document.title = 'Hello';"
             "      });"
             "    });"
             "    const cancelled = requestAnimationFrame(() => { ++calls; });"
             "  }"
             "});";
        if (input) {
            NSString *requireClicks = pointer ? @"true" : @"false";
            scriptText = [NSString stringWithFormat:
                @"const requireClicks = %@;"
                 "let primary=false, secondary=false, control=false;"
                 "const focus=[];"
                 "if (!requireClicks) {"
                 "  for (let i=1;i<=3;i++) {"
                 "    const field=document.createElement('input');"
                 "    field.addEventListener('focus',()=>focus.push(i));"
                 "    document.documentElement.append(field);"
                 "  }"
                 "}"
                 "window.addEventListener('mousedown', e => {"
                 "  if (e.button===0 && !e.ctrlKey) primary=true;"
                 "});"
                 "window.addEventListener('contextmenu', e => {"
                 "  e.preventDefault();"
                 "  if (e.ctrlKey) control=true; else secondary=true;"
                 "});"
                 "window.addEventListener('keydown', e => {"
                 "  const ready = requireClicks ? primary && secondary && control :"
                 "      focus.join(',') === '1,2,3,1,3';"
                 "  if (e.key==='a' && ready) {"
                 "    document.documentElement.style.backgroundColor = '#18c058';"
                 "    document.title = 'Hello';"
                 "  }"
                 "});"
                 "document.title = 'Ready';", requireClicks];
        }
        if (![scriptText writeToURL:script atomically:YES encoding:NSUTF8StringEncoding error:NULL] ||
            ![@"<title>Initial</title><script src='app.js'></script>" writeToURL:file
                                                                      atomically:YES
                                                                        encoding:NSUTF8StringEncoding
                                                                           error:NULL])
            return 3;
        [view loadRequest:[NSURLRequest requestWithURL:file]];
        // A media task can finish after the navigation callback.
        for (int i = 0; i < 800 && !done; ++i) {
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.1]];
            if (input) {
                for (int j = 0; j < 20; ++j) {
                    id event = [app nextEventMatchingMask:~0UL untilDate:[NSDate dateWithTimeIntervalSinceNow:0]
                                                   inMode:NSDefaultRunLoopMode dequeue:YES];
                    if (!event) break;
                    [app sendEvent:event];
                }
            }
            if (!loaded || checking || done) continue;
            checking = 1;
            [view evaluateJavaScript:@"document.title"
                completionHandler:^(id title, NSError *error) {
                    checking = 0;
                    if (error) done = -1;
                    else if ([title isEqual:@"Hello"]) done = 1;
                    else if (input && loaded == 1 && [title isEqual:@"Ready"]) {
                        loaded = 2;
                        fprintf(stderr, "READY for keyboard\n");
                    }
                }];
        }
        if (done != 1)
            return 2;
        // Give the private compositor time to observe the script-driven color.
        for (int i = 0; i < 50; ++i)
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.1]];
        if (pointer) puts("PASS primary and context clicks in WebKit");
        if (input && !pointer) puts("PASS forward and backward focus traversal in WebKit");
        if (input) puts("PASS keyboard in WebKit");
        puts("PASS WebKit file navigation and external JavaScript");
        return 0;
    }
}
