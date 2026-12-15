// SPDX-License-Identifier: GPL-3.0-or-later
#import "FoundationABI.h"

@interface NSMethodSignature : NSObject
- (instancetype)initWithObjCTypes:(const char *)types;
@end
@interface NSObject (TypeCheck)
+ (Class)class;
@end
@interface NSData : NSObject
+ (instancetype)dataWithBytes:(const void *)bytes length:(unsigned long)size;
@end
@interface NSMutableDictionary : NSObject
- (unsigned long)count;
- (id)objectForKey:(id)key;
- (void)setObject:(id)object forKey:(id)key;
@end

// Memoize the immutable result of Darling's type parser. Cache a copy of
// the full encoding, never the caller's pointer or a selector alone.
@implementation NSMethodSignature (ParsedTypes)
+ (instancetype)signatureWithObjCTypes:(const char *)types {
    if (!types || !*types) return 0;
    unsigned long length = __builtin_strlen(types);
    if (self != [NSMethodSignature class] || length > 1024)
        return [[self alloc] initWithObjCTypes:types];
    static NSMutableDictionary *cache;
    NSData *key = [NSData dataWithBytes:types length:length];
    @synchronized(self) {
        if (!cache) cache = [NSMutableDictionary new];
        NSMethodSignature *signature = [cache objectForKey:key];
        if (!signature) {
            signature = [[self alloc] initWithObjCTypes:types];
            if (signature && cache.count < 4096) {
                [cache setObject:signature forKey:key];
            }
        }
        return signature;
    }
}
@end
