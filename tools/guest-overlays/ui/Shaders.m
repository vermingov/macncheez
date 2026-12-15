// SPDX-License-Identifier: GPL-3.0-or-later
#import "LayerKernel.h"

extern id MTLCreateSystemDefaultDevice(void) __attribute__((ns_returns_retained));
@protocol ShaderDevice
- (id)newLibraryWithURL:(NSURL *)url error:(NSError **)error;
@end
@protocol ShaderLibrary
- (id)newFunctionWithName:(NSString *)name;
@end
@protocol ShaderFunction
- (unsigned long)functionType;
@end
@interface NSMutableDictionary : NSObject
- (id)objectForKey:(id)key;
- (void)setObject:(id)object forKey:(id)key;
@end
extern int strcmp(const char *, const char *);
@implementation DarlingLayerKernel {
    id<LayerDevice> _device;
    id<LayerResources> _queue;
    id _pipeline, _sampler;
    NSString *_layout;
    Count _count;
}
- (instancetype)initWithDevice:(id)device function:(id)function layout:(NSString *)layout {
    if ((self = [super init])) {
        _device = device;
        NSError *error = 0;
        _pipeline = [_device newComputePipelineStateWithFunction:function error:&error];
        if (!_pipeline) return 0;
        _queue = [_device newCommandQueue];
        MTLSamplerDescriptor *descriptor = [MTLSamplerDescriptor new];
        [descriptor setMinFilter:1];
        [descriptor setMagFilter:1];
        _sampler = [_device newSamplerStateWithDescriptor:descriptor];
        if (!_queue || !_sampler || !layout) return 0;
        _layout = layout;
        for (const char *p = [layout UTF8String]; *p; ++p) {
            if (*p < '1' || *p > '4') return 0;
            _count += *p - '0';
        }
    }
    return self;
}
- (Count)functionType { return 5; } // MTLFunctionTypeVisible
- (_Bool)matches:(const char *)layout { return !strcmp([_layout UTF8String], layout); }
- (_Bool)apply:(const float *)values length:(Count)n pixels:(unsigned char *)rgba
         width:(Count)width height:(Count)height stride:(Count)stride scale:(float)scale {
    if (n != _count || (n && !values) || !width || !height || width > 16384 || height > 16384 ||
        width * height > 16777216 || stride < 4 * width || !(scale > 0) || !__builtin_isfinite(scale))
        return 0;
    @autoreleasepool {
        // RGBA8Unorm, normalized coordinates, clamp-to-edge and linear filtering.
        MTLTextureDescriptor *descriptor =
            [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:70 width:width height:height mipmapped:0];
        [descriptor setUsage:1];
        id<LayerResources> input = [_device newTextureWithDescriptor:descriptor];
        id<LayerResources> output = [_device newBufferWithLength:16 * width * height options:0];
        id<LayerResources> params = [_device newBufferWithLength:sizeof(float) * (3 + n) options:0];
        float *p = [params contents];
        if (!input || !output || !p) return 0;
        p[0] = width;
        p[1] = height;
        p[2] = 1 / scale;
        if (n) __builtin_memcpy(p + 3, values, n * sizeof(float));
        ShaderSize grid = {width, height, 1};
        [input replaceRegion:(ShaderRegion){{0,0,0}, grid} mipmapLevel:0 withBytes:rgba bytesPerRow:stride];
        id<LayerResources> commands = [_queue commandBuffer];
        id<LayerResources> encoder = [commands computeCommandEncoder];
        if (!encoder) return 0;
        [encoder setComputePipelineState:_pipeline];
        [encoder setBuffer:output offset:0 atIndex:0];
        [encoder setBuffer:params offset:0 atIndex:1];
        [encoder setTexture:input atIndex:0];
        [encoder setSamplerState:_sampler atIndex:0];
        [encoder dispatchThreadgroups:grid threadsPerThreadgroup:(ShaderSize){1,1,1}];
        [encoder endEncoding];
        [commands commit];
        [commands waitUntilCompleted];
        if ([commands status] != 4) return 0;
        const float *result = [output contents];
        if (!result) return 0;
        for (Count y = 0; y < height; ++y) {
            unsigned char *dst = rgba + y * stride;
            for (Count i = 0; i < width * 4; ++i) {
                float value = *result++;
                dst[i] = !(value > 0) ? 0 : value >= 1 ? 255 : value * 255 + 0.5f;
            }
        }
        return 1;
    }
}
@end

static id cachedLayer(id<ShaderDevice> device, NSURL *url, NSString *name, int *status) {
    if (![url isFileURL]) return 0;
    NSString *directory = @"/System/Library/Frameworks/SwiftUI.framework/Versions/A/Layers";
    NSArray *index = [NSArray arrayWithContentsOfFile:[directory stringByAppendingPathComponent:@"index.plist"]];
    NSData *source = 0;
    for (Count i = 0; i < [index count]; i++) {
        NSDictionary *record = [index objectAtIndex:i];
        if (![[record objectForKey:@"name"] isEqualToString:name]) continue;
        if (!source) source = [NSData dataWithContentsOfURL:url];
        if (![source isEqualToData:[record objectForKey:@"source"]]) continue;
        NSString *path = [directory stringByAppendingPathComponent:[record objectForKey:@"kernel"]];
        NSError *error = 0;
        id<ShaderLibrary> library = [device newLibraryWithURL:[NSURL fileURLWithPath:path] error:&error];
        id kernel = [library newFunctionWithName:@"darlingLayer"];
        id result = kernel ? [[DarlingLayerKernel alloc] initWithDevice:device function:kernel
                                                               layout:[record objectForKey:@"layout"]] : 0;
        if (!result) *status = 2;
        return result;
    }
    return 0;
}

_Bool shaderAccepts(id function, const char *layout) {
    return [function isKindOfClass:[DarlingLayerKernel class]] && [(DarlingLayerKernel *)function matches:layout];
}
_Bool applyLayer(id function, const float *values, Count n, unsigned char *pixels,
                 Count w, Count h, Count stride, float scale) {
    return [function isKindOfClass:[DarlingLayerKernel class]] &&
        [(DarlingLayerKernel *)function apply:values length:n pixels:pixels width:w height:h stride:stride scale:scale];
}

@implementation DarlingShaderLibrary {
    NSURL *_url;
    id<ShaderLibrary> _library;
    NSMutableDictionary *_functions;
}
- (instancetype)initWithURL:(NSURL *)url {
    if ((self = [super init])) {
        _url = url;
        _functions = [NSMutableDictionary new];
    }
    return self;
}
- (id)function:(NSString *)name status:(int *)status {
    @synchronized (self) {
        *status = 0;
        id function = [_functions objectForKey:name];
        if (function) return function;
        if (!_library) {
            id<ShaderDevice> device = MTLCreateSystemDefaultDevice();
            if (!device) { *status = 1; return 0; }
            function = cachedLayer(device, _url, name, status);
            if (*status) return 0;
            if (function) {
                [_functions setObject:function forKey:name];
                return function;
            }
            NSError *error = 0;
            _library = [device newLibraryWithURL:_url error:&error];
            if (!_library) { *status = 2; return 0; }
        }
        function = [_library newFunctionWithName:name];
        if (!function) { *status = 3; return 0; }
        [_functions setObject:function forKey:name];
        return function;
    }
}
@end

unsigned long shaderStage(id function) {
    return [(id<ShaderFunction>)function functionType];
}
