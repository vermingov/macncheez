// SPDX-License-Identifier: GPL-3.0-or-later
#import "Bilinear.h"

extern id MTLCreateSystemDefaultDevice(void) __attribute__((ns_returns_retained));
extern int printf(const char *, ...);
#define CHECK(x) do { if (!(x)) { printf("Image scaling failed at line %d\n", __LINE__); return 1; } } while (0)
typedef id<LayerResources,ScaleTexture> Texture;

static Texture texture(id<LayerDevice> device, Count width, Count height) {
    MTLTextureDescriptor *desc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:70
        width:width height:height mipmapped:0];
    [desc setUsage:3];
    return [device newTextureWithDescriptor:desc];
}

static int render(MPSImageBilinearScale *filter, id<LayerResources> queue, Texture input,
                  Texture output, unsigned char *pixels) {
    id<LayerResources> commands = [queue commandBuffer];
    [filter encodeToCommandBuffer:commands sourceTexture:input destinationTexture:output];
    [commands commit];
    [commands waitUntilCompleted];
    if (commands.status != 4) return 0;
    [output getBytes:pixels bytesPerRow:4 * output.width
          fromRegion:(ShaderRegion){{0,0,0},{output.width,output.height,1}} mipmapLevel:0];
    return 1;
}

int main(void) {
    @autoreleasepool {
        id<LayerDevice> device = MTLCreateSystemDefaultDevice();
        id<LayerResources> queue = [device newCommandQueue];
        Texture input = texture(device, 2, 2), output = texture(device, 4, 4);
        CHECK(device && input && output && queue);
        unsigned char rgba[] = {0,0,7,255, 200,0,7,255, 0,200,7,255, 200,200,7,255};
        [input replaceRegion:(ShaderRegion){{0,0,0},{2,2,1}} mipmapLevel:0 withBytes:rgba bytesPerRow:8];
        MPSImageBilinearScale *filter = [[MPSImageBilinearScale alloc] initWithDevice:device];
        CHECK(filter && !filter.scaleTransform && filter.device == device);
        unsigned char pixels[64];
        CHECK(render(filter, queue, input, output, pixels));
        int expected[] = {0, 50, 150, 200};
        for (int i = 0; i < 16; ++i) {
            unsigned char *p = pixels + i * 4;
            CHECK(__builtin_abs(p[0] - expected[i % 4]) <= 1);
            CHECK(__builtin_abs(p[1] - expected[i / 4]) <= 1);
            CHECK(p[2] == 7 && p[3] == 255);
        }
        MPSScaleTransform transform = {1,1,0,0};
        filter.scaleTransform = &transform;
        transform.scaleX = 0;
        CHECK(filter.scaleTransform->scaleX == 1);
        filter.clipRect = (ShaderRegion){{2,2,0},{8,8,1}};
        CHECK(render(filter, queue, input, output, pixels));
        CHECK(pixels[40] == 0 && pixels[41] == 0 && pixels[44] == 200 && pixels[57] == 200);
        CHECK(__builtin_abs(pixels[20] - 50) <= 1);
        filter.scaleTransform = 0;
        output = texture(device, 1, 1);
        filter.clipRect = (ShaderRegion){{0,0,0},{1,1,1}};
        CHECK(render(filter, queue, input, output, pixels));
        CHECK(__builtin_abs(pixels[0] - 100) <= 1 && __builtin_abs(pixels[1] - 100) <= 1);
        printf("Metal bilinear enlargement, clip intersection, copied transform and reduction passed\n");
    }
}
