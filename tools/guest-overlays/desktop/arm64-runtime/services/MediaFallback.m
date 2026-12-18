// SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import <objc/runtime.h>

// The guest WebKit build excludes HTML media. For documents that create
// media elements, report unsupported sources through the play promise
// instead of throwing a synchronous missing-method exception. Never signal
// playback or replace an existing media implementation.
// https://html.spec.whatwg.org/multipage/media.html#dom-media-play
// https://developer.apple.com/documentation/webkit/wkusercontentcontroller/adduserscript(_:)
static const unsigned char sourceBytes[] = {
#embed "MediaFallback.js"
};

extern BOOL MCUsesSoftwarePresentation(void);
static const unsigned char frameBytes[] = {
#embed "SoftwareFrames.js"
};

@interface WKUserScript : NSObject
- (instancetype)initWithSource:(NSString *)source injectionTime:(NSInteger)time forMainFrameOnly:(BOOL)main;
@property(readonly) NSString *source;
@end
@interface WKUserContentController : NSObject
@property(readonly) NSArray<WKUserScript *> *userScripts;
- (void)addUserScript:(WKUserScript *)script;
@end
@interface WKWebViewConfiguration : NSObject
@property(readonly) WKUserContentController *userContentController;
@end
@interface WKWebView : NSObject
- (instancetype)initWithFrame:(NSRect)frame configuration:(WKWebViewConfiguration *)config;
@end
static void installScript(WKUserContentController *controller, const unsigned char *bytes, NSUInteger length) {
    NSString *source = [[NSString alloc] initWithBytes:bytes length:length encoding:NSUTF8StringEncoding];
    for (WKUserScript *script in controller.userScripts) {
        if ([script.source isEqualToString:source]) return;
    }
    WKUserScript *script = [[WKUserScript alloc] initWithSource:source injectionTime:0 forMainFrameOnly:NO];
    [controller addUserScript:script];
}

@implementation WKWebView (MediaFallback)
+ (void)load {
    method_exchangeImplementations(class_getInstanceMethod(self, @selector(initWithFrame:configuration:)),
                                   class_getInstanceMethod(self, @selector(initWithMediaFrame:configuration:)));
}
- (instancetype)initWithMediaFrame:(NSRect)frame configuration:(WKWebViewConfiguration *)config {
    WKUserContentController *controller = config.userContentController;
    if (controller) {
        installScript(controller, sourceBytes, sizeof(sourceBytes));
        if (MCUsesSoftwarePresentation()) installScript(controller, frameBytes, sizeof(frameBytes));
    }
    return [self initWithMediaFrame:frame configuration:config];
}
@end
