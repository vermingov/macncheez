// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "MetalABI.h"

typedef struct { double scaleX, scaleY, translateX, translateY; } MPSScaleTransform;
typedef struct { long x, y, z; } MPSOffset;
@interface MPSKernel : NSObject
@end
@interface MPSUnaryImageKernel : MPSKernel
@end
@interface MPSImageScale : MPSUnaryImageKernel
@property(nonatomic) const MPSScaleTransform *scaleTransform;
@property(nonatomic) ShaderRegion clipRect;
@property(nonatomic) MPSOffset offset;
@property(nonatomic) Count edgeMode;
@property(nonatomic, readonly) id device;
- (instancetype)initWithDevice:(id)device;
@end
@interface MPSImageBilinearScale : MPSImageScale
- (void)encodeToCommandBuffer:(id)commands sourceTexture:(id)source destinationTexture:(id)destination;
@end

@protocol ScaleTexture
- (Count)width;
- (Count)height;
- (void)getBytes:(void *)buffer bytesPerRow:(Count)stride fromRegion:(ShaderRegion)region mipmapLevel:(Count)level;
@end
