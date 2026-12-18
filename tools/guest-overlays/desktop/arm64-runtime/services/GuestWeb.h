// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../../../FoundationABI.h"
#include "../../../modules/Geometry.h"
#pragma clang assume_nonnull begin
@interface WKPDFConfiguration : NSObject
- (instancetype)init;
@end
@interface WKWebView : NSObject @end
@interface WKFrameInfo : NSObject @end
@interface WKContentWorld : NSObject @end
_Bool MCGetPDFRect(WKPDFConfiguration *, CGRect *);
void MCSetPDFRect(WKPDFConfiguration *, const CGRect *_Nullable);
void MCPDF(WKWebView *, WKPDFConfiguration *, void (^)(const void *_Nullable, long, NSError *_Nullable));
void MCJavaScript(WKWebView *, id, id, WKFrameInfo *_Nullable, WKContentWorld *,
                  void (^)(id _Nullable, NSError *_Nullable));
#pragma clang assume_nonnull end
