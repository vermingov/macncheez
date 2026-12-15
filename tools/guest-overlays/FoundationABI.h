#pragma once
// The narrow Objective-C ABI used by the standalone build. No Apple SDK is needed.
__attribute__((objc_root_class))
@interface NSObject {
  Class isa;
}
+ (instancetype)alloc;
+ (instancetype)new;
- (instancetype)init;
@end
@interface NSString : NSObject
@end
@interface NSUUID : NSObject
+ (instancetype)UUID;
- (NSString *)UUIDString;
@end
@interface NSError : NSObject
+ (instancetype)errorWithDomain:(NSString *)domain
                           code:(long)code
                       userInfo:(id)userInfo;
@end
