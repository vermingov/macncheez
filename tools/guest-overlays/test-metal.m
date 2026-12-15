// SPDX-License-Identifier: GPL-3.0-or-later
#import "FoundationABI.h"
extern int printf(const char *,...);
@interface NSString (Text)
+ (instancetype)stringWithUTF8String:(const char *)text;
- (const char *)UTF8String;
@end
@interface NSError (Text)
- (NSString *)localizedDescription;
@end
@interface NSURL : NSObject
+ (instancetype)fileURLWithPath:(NSString *)path;
@end
typedef struct { unsigned long width, height, depth; } MTLSize;
@interface NSObject (Metal)
- (id)newComputePipelineStateWithFunction:(id)function error:(NSError **)error;
- (id)newCommandQueue;
- (id)newBufferWithBytes:(const void *)ptr length:(unsigned long)length options:(unsigned long)options;
- (void *)contents;
- (id)commandBuffer;
- (id)computeCommandEncoder;
- (void)setComputePipelineState:(id)state;
- (void)setBuffer:(id)buffer offset:(unsigned long)offset atIndex:(unsigned long)index;
- (void)dispatchThreadgroups:(MTLSize)grid threadsPerThreadgroup:(MTLSize)group;
- (void)endEncoding;
- (void)commit;
- (void)waitUntilCompleted;
- (unsigned long)status;
- (id)newLibraryWithURL:(NSURL *)url error:(NSError **)error;
- (id)newLibraryWithSource:(NSString *)source options:(id)options error:(NSError **)error;
- (id)newFunctionWithName:(NSString *)name;
- (NSString *)name;
@end
extern id MTLCreateSystemDefaultDevice(void) __attribute__((ns_returns_retained));
int main(int argc, char **argv) {
    @autoreleasepool {
        id device = MTLCreateSystemDefaultDevice();
        if (!device) { printf("No Metal device\n"); return 2; }
        printf("Metal device %s\n", [[device name] UTF8String]);
        NSError *error = 0;
        if (argc > 1) {
            NSURL *url = [NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[1]]];
            id library = [device newLibraryWithURL:url error:&error];
            if (!library) { printf("Library failed: %s\n", [[error localizedDescription] UTF8String]); return 3; }
            printf("Metal opened library\n");
        } else {
            NSString *source = @"#include <metal_stdlib>\nusing namespace metal;\nkernel void square(device float *a [[buffer(0)]], uint n [[thread_position_in_grid]]) {a[n] *= a[n];}";
            id library = [device newLibraryWithSource:source options:0 error:&error];
            if (!library) { printf("Source failed: %s\n", [[error localizedDescription] UTF8String]); return 4; }
            id function = [library newFunctionWithName:@"square"];
            if (!function) return 5;
            id pipeline = [device newComputePipelineStateWithFunction:function error:&error];
            if (!pipeline) {
                printf("Pipeline failed: %s\n", [[error localizedDescription] UTF8String]);
                return 6;
            }
            float input[] = {-3, 0, 0.5, 5};
            id buffer = [device newBufferWithBytes:input length:sizeof input options:0];
            id queue = [device newCommandQueue];
            id commands = [queue commandBuffer];
            id encoder = [commands computeCommandEncoder];
            if (!buffer || !encoder) return 7;
            [encoder setComputePipelineState:pipeline];
            [encoder setBuffer:buffer offset:0 atIndex:0];
            [encoder dispatchThreadgroups:(MTLSize){1,1,1} threadsPerThreadgroup:(MTLSize){4,1,1}];
            [encoder endEncoding];
            [commands commit];
            [commands waitUntilCompleted];
            if ([commands status] != 4) return 8;
            float *result = [buffer contents];
            if (!result) return 9;
            for (int i = 0; i < 4; ++i)
                if (result[i] != input[i] * input[i]) return 10;
            printf("Metal compiled and ran a four-thread kernel and returned all four squares\n");
        }
    }
    return 0;
}
