// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "FoundationABI.h"

typedef unsigned long Count;
typedef struct { Count x, y, z; } ShaderSize;
typedef struct { ShaderSize origin, size; } ShaderRegion;
@interface MTLTextureDescriptor : NSObject
+ (instancetype)texture2DDescriptorWithPixelFormat:(Count)format width:(Count)w
                                           height:(Count)h mipmapped:(signed char)mips;
- (void)setUsage:(Count)usage;
@end
@interface MTLSamplerDescriptor : NSObject
- (void)setMinFilter:(Count)mode;
- (void)setMagFilter:(Count)mode;
@end

@protocol LayerDevice
- (id)newComputePipelineStateWithFunction:(id)function error:(NSError **)error;
- (id)newCommandQueue;
- (id)newSamplerStateWithDescriptor:(MTLSamplerDescriptor *)descriptor;
- (id)newTextureWithDescriptor:(MTLTextureDescriptor *)descriptor;
- (id)newBufferWithLength:(Count)length options:(Count)options;
@end
@protocol LayerResources
- (void)replaceRegion:(ShaderRegion)region mipmapLevel:(Count)level
            withBytes:(const void *)pixels bytesPerRow:(Count)stride;
- (void *)contents;
- (id)commandBuffer;
- (id)computeCommandEncoder;
- (void)setComputePipelineState:(id)pipeline;
- (void)setBuffer:(id)buffer offset:(Count)offset atIndex:(Count)index;
- (void)setTexture:(id)texture atIndex:(Count)index;
- (void)setSamplerState:(id)sampler atIndex:(Count)index;
- (void)dispatchThreadgroups:(ShaderSize)grid threadsPerThreadgroup:(ShaderSize)threads;
- (void)endEncoding;
- (void)commit;
- (void)waitUntilCompleted;
- (Count)status;
@end
