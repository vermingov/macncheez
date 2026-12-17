// SPDX-License-Identifier: GPL-3.0-or-later
#import "Bilinear.h"

@protocol ScaleDevice <LayerDevice>
- (id)newLibraryWithSource:(NSString *)source options:(id)options error:(NSError **)error;
- (id)newBufferWithBytes:(const void *)ptr length:(Count)length options:(Count)options;
@end
@protocol ScaleLibrary
- (id)newFunctionWithName:(NSString *)name;
@end
@interface MTLSamplerDescriptor (Address)
- (void)setSAddressMode:(Count)mode;
- (void)setTAddressMode:(Count)mode;
@end
@interface NSObject (ScaleCopy)
- (Class)class;
@end
@interface NSException : NSObject
+ (void)raise:(NSString *)name format:(NSString *)message, ...;
@end
extern NSString *const NSInvalidArgumentException;
extern NSString *const NSInternalInconsistencyException;

@implementation MPSImageScale {
    MPSScaleTransform _transform;
    signed char _explicit;
}
- (instancetype)initWithDevice:(id)device {
    if (!device) return 0;
    if ((self = [super init])) {
        _device = device;
        _clipRect = (ShaderRegion){{0,0,0}, {~0UL,~0UL,~0UL}};
        _edgeMode = 1; // Clamp the filter footprint at the source boundary.
    }
    return self;
}
- (void)setScaleTransform:(const MPSScaleTransform *)value {
    _explicit = value != 0;
    if (value) _transform = *value;
}
- (const MPSScaleTransform *)scaleTransform {
    return _explicit ? &_transform : 0;
}
- (id)copyWithZone:(void *)zone device:(id)device {
    MPSImageScale *copy = [[[self class] alloc] initWithDevice:device];
    copy.scaleTransform = self.scaleTransform;
    copy.offset = self.offset;
    copy.clipRect = self.clipRect;
    copy.edgeMode = self.edgeMode;
    return copy;
}
- (id)copyWithZone:(void *)zone {
    return [self copyWithZone:zone device:self.device];
}
@end

// Each thread maps one destination pixel center into normalized source
// coordinates. Metal interpolates the four neighbors in the texture format.
static NSString *const kernel =
    @"#include <metal_stdlib>\nusing namespace metal;\n"
    "kernel void scale_image(texture2d<float> src [[texture(0)]],"
    "texture2d<float, access::write> dst [[texture(1)]],"
    "sampler linearSampler [[sampler(0)]], constant float *p [[buffer(0)]],"
    "uint2 g [[thread_position_in_grid]]) {"
    "float2 uv = (float2(g) + 0.5f) * float2(p[0], p[1]) + float2(p[2], p[3]);"
    "dst.write(src.sample(linearSampler, uv, level(0.0f)), g + uint2(p[4], p[5]));"
    "}";

@implementation MPSImageBilinearScale {
    id _pipeline;
}
- (void)encodeToCommandBuffer:(id)commands sourceTexture:(id)source destinationTexture:(id)destination {
    id<ScaleTexture> src = source, dst = destination;
    id<ScaleDevice> device = self.device;
    ShaderRegion clip = self.clipRect;
    MPSOffset offset = self.offset;
    Count w = dst.width, h = dst.height;
    if (!commands || !src.width || !src.height || !w || !h || src == dst || self.edgeMode > 1 || offset.z) {
        [NSException raise:NSInvalidArgumentException format:@"Expected distinct 2D textures and zero or clamp edge mode"];
        return;
    }
    if (clip.origin.x >= w || clip.origin.y >= h || clip.origin.z || !clip.size.z) return;
    Count nx = w - clip.origin.x, ny = h - clip.origin.y;
    if (clip.size.x < nx) nx = clip.size.x;
    if (clip.size.y < ny) ny = clip.size.y;
    if (!nx || !ny) return;
    const MPSScaleTransform *explicit = self.scaleTransform;
    MPSScaleTransform t = explicit ? *explicit :
        (MPSScaleTransform){ (double)w / src.width, (double)h / src.height, 0, 0 };
    if (!t.scaleX || !t.scaleY || !__builtin_isfinite(t.scaleX) || !__builtin_isfinite(t.scaleY) ||
        !__builtin_isfinite(t.translateX) || !__builtin_isfinite(t.translateY)) {
        [NSException raise:NSInvalidArgumentException format:@"Invalid scale transform"];
        return;
    }
    if (!_pipeline) {
        NSError *error = 0;
        id<ScaleLibrary> library = [device newLibraryWithSource:kernel options:0 error:&error];
        id function = [library newFunctionWithName:@"scale_image"];
        if (function) _pipeline = [device newComputePipelineStateWithFunction:function error:&error];
        if (!_pipeline) {
            [NSException raise:NSInternalInconsistencyException format:@"Metal could not compile image scaling: %@", error];
            return;
        }
    }
    double dx = 1.0 / (src.width * t.scaleX), dy = 1.0 / (src.height * t.scaleY);
    float p[] = {dx, dy, (double)offset.x / src.width - t.translateX * dx,
                 (double)offset.y / src.height - t.translateY * dy, clip.origin.x, clip.origin.y};
    id params = [device newBufferWithBytes:p length:sizeof(p) options:0];
    MTLSamplerDescriptor *descriptor = [MTLSamplerDescriptor new];
    [descriptor setMinFilter:1];
    [descriptor setMagFilter:1];
    Count address = self.edgeMode ? 0 : 4; // ClampToEdge / ClampToZero
    [descriptor setSAddressMode:address];
    [descriptor setTAddressMode:address];
    id sampler = [device newSamplerStateWithDescriptor:descriptor];
    id<LayerResources> encoder = params && sampler ? [commands computeCommandEncoder] : 0;
    if (!encoder) {
        [NSException raise:NSInternalInconsistencyException format:@"Cannot encode image scaling"];
        return;
    }
    [encoder setComputePipelineState:_pipeline];
    [encoder setBuffer:params offset:0 atIndex:0];
    [encoder setTexture:source atIndex:0];
    [encoder setTexture:destination atIndex:1];
    [encoder setSamplerState:sampler atIndex:0];
    [encoder dispatchThreadgroups:(ShaderSize){nx,ny,1} threadsPerThreadgroup:(ShaderSize){1,1,1}];
    [encoder endEncoding];
}
@end
