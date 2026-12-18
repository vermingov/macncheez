// SPDX-License-Identifier: GPL-3.0-or-later
// Runs only inside check-guest's disposable prefix and private compositor.
#import <Foundation/Foundation.h>
#include <stdio.h>
@interface NSApplication : NSObject
+ (instancetype)sharedApplication;
- (void)finishLaunching;
@end
@interface NSWindow : NSObject
- (instancetype)initWithContentRect:(NSRect)rect
                          styleMask:(unsigned long)mask
                            backing:(unsigned long)store
                              defer:(_Bool)defer;
- (void)setTitle:(NSString *)title;
- (void)setContentView:(id)view;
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
static int done;
@interface Delegate : NSObject
@end
@implementation Delegate
- (void)webView:(WKWebView *)v didFinishNavigation:(id)nav {

    [v evaluateJavaScript:@"document.title"
        completionHandler:^(id title, NSError *error) {
            fprintf(stderr, "title match %d error %ld\n", [title isEqual:@"Hello"], (long)error.code);
            done = [title isEqual:@"Hello"] ? 1 : -1;
        }];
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
int main(void) {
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
        NSURL *file = [NSURL fileURLWithPath:@"/tmp/index.html"];
        NSURL *script = [NSURL fileURLWithPath:@"/tmp/app.js"];
        if (![@"document.documentElement.style.backgroundColor = '#18c058'; document.title = 'Hello'" writeToURL:script
                                          atomically:YES
                                            encoding:NSUTF8StringEncoding
                                               error:NULL] ||
            ![@"<title>Initial</title><script src='app.js'></script>" writeToURL:file
                                                                      atomically:YES
                                                                        encoding:NSUTF8StringEncoding
                                                                           error:NULL])
            return 3;
        [view loadRequest:[NSURLRequest requestWithURL:file]];
        for (int i = 0; i < 800 && !done; ++i)
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.1]];
        if (done != 1)
            return 2;
        // Give the private compositor time to observe the script-driven color.
        for (int i = 0; i < 50; ++i)
            [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.1]];
        puts("PASS WebKit file navigation and external JavaScript");
        return 0;
    }
}
