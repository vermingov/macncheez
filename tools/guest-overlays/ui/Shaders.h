// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../FoundationABI.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
#pragma clang assume_nonnull begin
@interface NSURL : NSObject
@end
@interface DarlingShaderLibrary : NSObject
- (instancetype)initWithURL:(NSURL *)url;
- (id _Nullable)function:(NSString *)name status:(int *)status;
@end
extern unsigned long shaderStage(id function);
#pragma clang assume_nonnull end
_Bool shaderAccepts(id _Nonnull function, const char *_Nonnull layout);
_Bool applyLayer(id _Nonnull function, const float *_Nullable values, unsigned long count,
                 unsigned char *_Nonnull pixels, unsigned long width, unsigned long height,
                 unsigned long stride, float scale);
