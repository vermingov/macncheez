// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "../FoundationABI.h"
#pragma clang diagnostic ignored "-Wnullability-completeness"
@interface NSURL : NSObject
@end
typedef unsigned long NSURLBookmarkResolutionOptions;
typedef signed char BOOL;
@interface NSData : NSObject
+ (instancetype)dataWithBytes:(const void *)bytes length:(unsigned long)length;
- (unsigned long)length;
- (const void *)bytes;
@end
@interface NSFileHandle : NSObject
- (NSData *_Nullable)readDataUpToLength:(unsigned long)length error:(NSError *_Nullable *_Nullable)error
    __attribute__((swift_name("readBlock(_:)")));
- (BOOL)writeData:(NSData *)data error:(NSError **)error;
- (instancetype)initWithFileDescriptor:(int)fd closeOnDealloc:(BOOL)close;
- (void)closeFile;
@end
@interface NSLock : NSObject
- (nonnull instancetype)init;
- (void)lock;
- (void)unlock;
@end
@protocol NSCopying
@end
@protocol NSMutableCopying
@end
@protocol NSCoding
@end
@interface NSURLRequest : NSObject <NSCopying, NSMutableCopying, NSCoding>
@end
@interface NSMutableURLRequest : NSURLRequest
@end
@interface NSURLResponse : NSObject
@end
@protocol NSURLSessionTaskDelegate
@end
@interface NSURLSessionTask : NSObject
@property(nonatomic, strong, nullable) id<NSURLSessionTaskDelegate> delegate;
- (void)cancel;
- (void)resume;
@end
@interface NSURLSessionDataTask : NSURLSessionTask
@end
@interface NSURLSession : NSObject
- (NSURLSessionDataTask *_Nonnull)dataTaskWithRequest:(NSURLRequest *_Nonnull)request
                                  completionHandler:(void (^_Nonnull)(NSData *_Nullable, NSURLResponse *_Nullable, NSError *_Nullable))completion
    __attribute__((swift_name("guestTask(_:completion:)")));
@end
typedef unsigned long NSDataBase64DecodingOptions;
typedef unsigned long NSDataReadingOptions;
typedef unsigned long NSDataWritingOptions;
typedef unsigned long NSDataBase64EncodingOptions;
@interface NSKeyedUnarchiver : NSObject
+ (nullable id)unarchiveTopLevelObjectWithData:(NSData *_Nonnull)bytes
                                        error:(NSError *_Nullable *_Nullable)error
    __attribute__((swift_name("decodeArchive(_:)")));
@end
@interface NSKeyedArchiver : NSObject
+ (NSData *)archivedDataWithRootObject:(id)root;
@end

typedef NSString *NSStringTransform __attribute__((swift_newtype(struct)));
@interface NSString (Transform)
- (nullable NSString *)stringByApplyingTransform:(nonnull NSStringTransform)transform reverse:(BOOL)reverse
    __attribute__((swift_name("applyingTransform(_:reverse:)")));
@end

@interface NSURLSessionWebSocketMessage : NSObject
- (nonnull instancetype)initWithData:(nonnull NSData *)data;
- (nonnull instancetype)initWithString:(nonnull NSString *)string;
@property(nullable, readonly, copy) NSData *data;
@property(nullable, readonly, copy) NSString *string;
@end
@interface NSURLSessionWebSocketTask : NSURLSessionTask
- (void)sendMessage:(nonnull NSURLSessionWebSocketMessage *)message completionHandler:(void (^_Nonnull)(NSError *_Nullable))handler
    __attribute__((swift_name("guestSend(_:completion:)")));
- (void)receiveMessageWithCompletionHandler:(void (^_Nonnull)(NSURLSessionWebSocketMessage *_Nullable, NSError *_Nullable))handler
    __attribute__((swift_name("guestReceive(completion:)")));
@end
