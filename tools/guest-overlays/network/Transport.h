// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#import "NetworkABI.h"
#define nil ((id)0)
typedef struct { size_t location, length; } Range;
typedef void (^Block)(void);
typedef void (^Completion)(id);
extern void dispatch_async(void *, Block);
extern void dispatch_after(uint64_t, void *, Block);
extern uint64_t dispatch_time(uint64_t, int64_t);
extern id objc_getAssociatedObject(id, const void *);
extern void objc_setAssociatedObject(id, const void *, id, unsigned long);
@interface NSObject (Network)
+ (Class)class;
- (signed char)isKindOfClass:(Class)cls;
- (signed char)isEqual:(id)value;
- (id)copy;
@end
@interface NSString (Network)
+ (instancetype)stringWithUTF8String:(const char *)text;
@end
@interface NSMutableDictionary : NSObject
- (void)setObject:(id)obj forKey:(id)key;
- (id)objectForKey:(id)key;
- (void)removeObjectForKey:(id)key;
@end
@interface NSMutableArray : NSObject
- (id)mutableCopy;
- (void)addObject:(id)object;
- (void)insertObject:(id)object atIndex:(size_t)index;
- (void)removeObjectAtIndex:(size_t)index;
- (void)removeAllObjects;
- (id)objectAtIndexedSubscript:(size_t)index;
- (size_t)count;
@end
@interface NSData : NSObject
+ (instancetype)dataWithBytes:(const void *)ptr length:(size_t)length;
- (size_t)length;
- (const void *)bytes;
- (instancetype)subdataWithRange:(Range)range;
@end
@interface NSMutableData : NSData
- (void *)mutableBytes;
- (void)appendData:(NSData *)data;
- (void)replaceBytesInRange:(Range)range withBytes:(const void *)ptr length:(size_t)n;
@end

// Narrow Objective-C declarations from the pinned Darling libnetwork
// connection.m and internal headers. The runtime supplies the ivar offsets.
@interface DarlingNWTLSOptions : NSObject @end
@interface NWConcrete_nw_parameters : NSObject {
@public
    int transport;
    id transport_options, tls;
}
@end
@interface DarlingNWRx : NSObject {
@public
    unsigned minimum, maximum;
    bool message;
}
@end
@interface NWConcrete_nw_connection : NSObject {
@public
    NWConcrete_nw_parameters *parameters;
    void *io;
    bool eofDelivered;
    NSMutableData *rbuf;
    NSMutableArray *receives;
}
- (instancetype)initWithEndpoint:(id)endpoint parameters:(id)p;
- (void)connected;
- (void)updateSources;
- (void)deliverState:(unsigned)state error:(id)error;
- (void)failWithDomain:(int)domain code:(int)code;
- (void)addReceive:(DarlingNWRx *)rx;
- (void)completeRx:(DarlingNWRx *)rx data:(NSData *)data complete:(bool)complete
           context:(id)ctx domain:(int)domain code:(int)code;
- (void)addSend:(NSData *)data context:(id)ctx complete:(bool)complete completion:(Completion)completion;
@end
extern int darling_nw_protocol_options_protocol(id);
extern id nw_parameters_create(void) PLUS_ONE;
enum { Ready = 3, Failed, Cancelled };
