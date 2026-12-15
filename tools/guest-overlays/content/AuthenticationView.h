// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "../InsertionIndicator.h"
@interface LAContext : NSObject
@end
@interface LAAuthenticationView : NSView
- (instancetype)initWithContext:(LAContext *)context;
- (instancetype)initWithContext:(LAContext *)context controlSize:(unsigned long)size;
@property(readonly,strong) LAContext *context;
@property(readonly) unsigned long controlSize;
@end
