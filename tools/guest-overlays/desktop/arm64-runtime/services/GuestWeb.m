// SPDX-License-Identifier: GPL-3.0-or-later
#import "GuestWeb.h"
@interface WKPDFConfiguration (GuestBridge)
@property(nonatomic) CGRect rect;
@end
@interface NSData : NSObject
- (const void *)bytes;
- (unsigned long)length;
@end
@interface WKWebView (GuestBridge)
- (void)createPDFWithConfiguration:(WKPDFConfiguration *)configuration
                 completionHandler:(void (^)(NSData *, NSError *))handler;
- (void)callAsyncJavaScript:(NSString *)body arguments:(id)arguments
                    inFrame:(WKFrameInfo *)frame inContentWorld:(WKContentWorld *)world
          completionHandler:(void (^)(id, NSError *))handler;
@end

extern const CGRect CGRectNull;
extern _Bool CGRectIsNull(CGRect);

_Bool MCGetPDFRect(WKPDFConfiguration *configuration, CGRect *result) {
    *result = configuration.rect;
    return !CGRectIsNull(*result);
}
void MCSetPDFRect(WKPDFConfiguration *configuration, const CGRect *rect) {
    configuration.rect = rect ? *rect : CGRectNull;
}
void MCPDF(WKWebView *view, WKPDFConfiguration *configuration,
           void (^reply)(const void *, long, NSError *)) {
    [view createPDFWithConfiguration:configuration completionHandler:^(NSData *data, NSError *error) {
        reply(data.bytes, data ? (long)data.length : -1, error);
    }];
}
void MCJavaScript(WKWebView *view, id body, id arguments, WKFrameInfo *frame, WKContentWorld *world,
                  void (^reply)(id, NSError *)) {
    [view callAsyncJavaScript:body arguments:arguments inFrame:frame inContentWorld:world
            completionHandler:reply];
}
