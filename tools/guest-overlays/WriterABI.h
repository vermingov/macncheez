// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "FoundationABI.h"
#include "modules/Media.h"

typedef signed char BOOL;
@interface NSString (Media)
+ (instancetype)stringWithUTF8String:(const char *)text;
- (BOOL)isEqualToString:(NSString *)other;
@end
@interface NSURL : NSObject
+ (instancetype)fileURLWithPath:(NSString *)path;
@end
@interface NSData : NSObject
+ (instancetype)dataWithContentsOfFile:(NSString *)path;
- (const void *)bytes;
- (size_t)length;
@end
@interface AVAssetWriterInput : NSObject
+ (instancetype)assetWriterInputWithMediaType:(NSString *)type outputSettings:(id)settings;
- (BOOL)appendSampleBuffer:(CMSampleBufferRef)sample;
- (void)markAsFinished;
@end
@class NSArray, NSDictionary;
@interface AVAssetWriter : NSObject
@property(nonatomic,copy) NSArray *metadata;
+ (instancetype)assetWriterWithURL:(NSURL *)url fileType:(NSString *)type error:(NSError **)error;
- (void)addInput:(AVAssetWriterInput *)input;
#ifndef DARLING_STANDALONE_OVERLAY
- (BOOL)startWriting;
#endif
- (void)startSessionAtSourceTime:(CMTime)time;
- (BOOL)finishWriting;
- (void)cancelWriting;
- (long)status;
- (NSError *)error;
@end
extern NSString *const AVFileTypeMPEG4;
extern NSString *const AVMediaTypeAudio;
@interface NSArray : NSObject
- (id)objectAtIndexedSubscript:(size_t)index;
- (size_t)count;
@end
@interface NSObject (WriterStorage)
- (id)valueForKey:(NSString *)key;
@end
@interface NSException : NSObject
+ (void)raise:(NSString *)name format:(NSString *)format, ...;
@end
extern NSString *const NSInvalidArgumentException;
extern NSString *const NSInternalInconsistencyException;
typedef unsigned long objc_AssociationPolicy;
enum { OBJC_ASSOCIATION_RETAIN_NONATOMIC = 1, OBJC_ASSOCIATION_COPY = 01403 };
extern void objc_setAssociatedObject(id, const void *, id, objc_AssociationPolicy);
extern id objc_getAssociatedObject(id, const void *);
typedef long long int64_t;
typedef int int32_t;
typedef unsigned char uint8_t;
typedef unsigned uint32_t;
typedef _Bool bool;
typedef struct AVAWMux AVAWMux;
typedef struct AVFormatContext AVFormatContext;
typedef struct AVIOContext AVIOContext;
typedef struct AVRational { int num, den; } AVRational;
extern int av_interleaved_write_frame(AVFormatContext *, void *);
extern void avio_flush(AVIOContext *);
extern bool AVAWMuxWrite(AVAWMux *, int, const uint8_t *, size_t, int64_t, int64_t, int64_t, bool);
extern CMTime CMTimeSubtract(CMTime, CMTime);
extern CMTime CMTimeConvertScale(CMTime, int32_t, int);
extern const CMTime kCMTimeZero;
#define CMTIME_IS_VALID(t) ((t).flags & 1)
enum { kCMTimeRoundingMethod_Default = 1 };
#define YES ((BOOL)1)
#define NO ((BOOL)0)
@interface AVAWTrackFormat : NSObject
@property int timeScale;
@end
@interface AVAWPacket : NSObject
@property CMTime pts, dts, duration;
@property(nonatomic, retain) NSData *data;
@property BOOL keyFrame;
@end
// Non-fragile Objective-C ivar offsets are exported by the pinned Darling
// build. Resolve just the members used by the shared packet-writing method.
@interface _AVAssetWriterState : NSObject {
@public
  char _lock;
  NSURL *_url;
  NSString *_fileType;
  long _status;
  NSError *_error;
  NSArray *_metadata;
  NSArray *_inputs;
  AVAWMux *_mux;
  BOOL _sessionStarted;
  CMTime _start;
}
@end
@interface _AVAssetWriterInputState : NSObject {
@public
  AVAssetWriter *_writer;
  char _lock;
  NSDictionary *_outputSettings;
  int _width, _height;
  unsigned _codecType;
  void *_session;
  CVBufferRef _held;
  CMTime _heldPTS, _heldDuration;
  double _frameRate;
}
@end
@interface AVAssetWriterInput (PacketWriter)
- (int)_stream;
- (AVAWTrackFormat *)_format;
@end
@interface AVAssetWriter (Failure)
- (void)_failLockedWithMessage:(NSString *)message;
@end

@interface NSObject (Metadata)
+ (Class)class;
- (BOOL)isKindOfClass:(Class)cls;
- (BOOL)respondsToSelector:(SEL)selector;
- (double)doubleValue;
- (id)retain;
@end
@interface NSString (Metadata)
- (const char *)UTF8String;
- (const char *)fileSystemRepresentation;
@end
@interface NSURL (Writer)
- (NSString *)path;
@end
@interface NSArray (Writer)
+ (instancetype)arrayWithObjects:(const id [])objects count:(size_t)count;
@end
@interface NSDictionary : NSObject
- (id)objectForKeyedSubscript:(id)key;
+ (instancetype)dictionaryWithObjects:(const id [])objects forKeys:(const id [])keys count:(size_t)count;
@end
@interface NSNumber : NSObject
+ (NSNumber *)numberWithInt:(int)x;
@end
@interface AVMetadataItem : NSObject
@end
// Both classes derive from NSObject in the pinned nightly.
#define DARLING_NIGHTLY_METADATA 1
@interface AVMutableMetadataItem : NSObject
@end
extern NSString *const AVMetadataCommonKeyTitle;
extern NSString *const AVMetadataCommonKeyDescription;
extern NSString *const AVMetadataKeySpaceCommon;
extern NSString *const AVFileTypeQuickTimeMovie;
extern NSString *const AVVideoCompressionPropertiesKey;
extern NSString *const AVVideoExpectedSourceFrameRateKey;
extern int pthread_mutex_lock(void *);
extern int pthread_mutex_unlock(void *);
extern NSError *AVAWMakeError(long, NSString *);
extern AVAWMux *AVAWMuxCreate(const char *, int, char *, size_t);
enum { AVAWMuxMP4, AVAWMuxMOV };
enum { AVAssetWriterStatusUnknown, AVAssetWriterStatusWriting,
       AVAssetWriterStatusCompleted, AVAssetWriterStatusFailed };
enum { AVAWErrorUnknown = -11800, AVAWErrorEncoderNotFound = -11834 };
typedef CVBufferRef CVPixelBufferRef;
extern CVPixelBufferRef CVPixelBufferRetain(CVPixelBufferRef);
extern void CVPixelBufferRelease(CVPixelBufferRef);
#define CMTIME_IS_NUMERIC(t) (((t).flags & 29) == 1)
#define nil ((id)0)
#define NULL ((void *)0)
@interface AVAssetWriter (VideoErrors)
- (void)_failWithError:(NSError *)error;
@end
@interface AVAssetWriterInput (VideoEncoding)
- (BOOL)_isFinished;
- (BOOL)_encodePixelBuffer:(CVPixelBufferRef)buffer presentationTime:(CMTime)pts duration:(CMTime)d;
@end
