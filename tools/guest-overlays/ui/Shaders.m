// SPDX-License-Identifier: GPL-3.0-or-later
#import "Shaders.h"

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
        if (!_library) {
            id<ShaderDevice> device = MTLCreateSystemDefaultDevice();
            if (!device) { *status = 1; return 0; }
            NSError *error = 0;
            _library = [device newLibraryWithURL:_url error:&error];
            if (!_library) { *status = 2; return 0; }
        }
        id function = [_functions objectForKey:name];
        if (!function) {
            function = [_library newFunctionWithName:name];
            if (!function) { *status = 3; return 0; }
            [_functions setObject:function forKey:name];
        }
        return function;
    }
}
@end

unsigned long shaderStage(id function) {
    return [(id<ShaderFunction>)function functionType];
}
