// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "Shaders.h"

#import "../MetalABI.h"
@interface NSObject (LayerType)
+ (Class)class;
- (signed char)isKindOfClass:(Class)cls;
@end
@interface NSString (LayerPaths)
- (NSString *)stringByAppendingPathComponent:(NSString *)component;
- (signed char)isEqualToString:(NSString *)other;
- (const char *)UTF8String;
@end
@interface NSURL (LayerPaths)
+ (instancetype)fileURLWithPath:(NSString *)path;
- (signed char)isFileURL;
@end
@interface NSData : NSObject
+ (instancetype)dataWithContentsOfURL:(NSURL *)url;
- (signed char)isEqualToData:(NSData *)data;
@end
@interface NSArray : NSObject
+ (instancetype)arrayWithContentsOfFile:(NSString *)path;
- (Count)count;
- (id)objectAtIndex:(Count)index;
@end
@interface NSDictionary : NSObject
- (id)objectForKey:(id)key;
@end
@interface DarlingLayerKernel : NSObject
- (instancetype)initWithDevice:(id)device function:(id)function layout:(NSString *)layout;
- (Count)functionType;
- (_Bool)matches:(const char *)layout;
- (_Bool)apply:(const float *)values length:(Count)n pixels:(unsigned char *)rgba
         width:(Count)width height:(Count)height stride:(Count)stride scale:(float)scale;
@end
