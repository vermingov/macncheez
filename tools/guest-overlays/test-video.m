// SPDX-License-Identifier: GPL-3.0-or-later
#import "WriterABI.h"

extern NSString *const AVVideoCodecKey, *const AVVideoCodecTypeH264;
extern NSString *const AVMediaTypeVideo, *const AVVideoWidthKey, *const AVVideoHeightKey;
extern int CVPixelBufferCreate(const void *, size_t, size_t, unsigned, const void *, CVPixelBufferRef *);
extern int CVPixelBufferLockBaseAddress(CVPixelBufferRef, unsigned long);
extern int CVPixelBufferUnlockBaseAddress(CVPixelBufferRef, unsigned long);
extern void *CVPixelBufferGetBaseAddress(CVPixelBufferRef);
extern size_t CVPixelBufferGetBytesPerRow(CVPixelBufferRef);
extern int puts(const char *);
extern void NSLog(NSString *, ...);
@interface AVAssetWriterInputPixelBufferAdaptor : NSObject
+ (instancetype)assetWriterInputPixelBufferAdaptorWithAssetWriterInput:(AVAssetWriterInput *)input
                                          sourcePixelBufferAttributes:(NSDictionary *)settings;
- (BOOL)appendPixelBuffer:(CVPixelBufferRef)buffer withPresentationTime:(CMTime)time;
@end

static int record(NSString *path, int rate) {
    AVAssetWriter *writer = [AVAssetWriter assetWriterWithURL:[NSURL fileURLWithPath:path]
                                                      fileType:AVFileTypeMPEG4 error:0];
    NSDictionary *options = @{
        AVVideoCodecKey: AVVideoCodecTypeH264, AVVideoWidthKey: @64, AVVideoHeightKey: @64,
        AVVideoCompressionPropertiesKey: @{ AVVideoExpectedSourceFrameRateKey: @(rate) }
    };
    AVAssetWriterInput *input = [AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo
                                                                outputSettings:options];
    AVAssetWriterInputPixelBufferAdaptor *adaptor =
        [AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input
                                                                         sourcePixelBufferAttributes:0];
    [writer addInput:input];
    if (![writer startWriting])
        return 2;
    [writer startSessionAtSourceTime:kCMTimeZero];
    for (int i = 0; i < 12; ++i) {
        CVPixelBufferRef buffer = 0;
        if (CVPixelBufferCreate(0, 64, 64, 'BGRA', 0, &buffer) ||
            CVPixelBufferLockBaseAddress(buffer, 0))
            return 3;
        uint8_t *base = CVPixelBufferGetBaseAddress(buffer);
        size_t pitch = CVPixelBufferGetBytesPerRow(buffer);
        for (int y = 0; y < 64; ++y) {
            uint8_t *pixel = base + y * pitch;
            for (int x = 0; x < 64; ++x) {
                *pixel++ = x * 4;
                *pixel++ = y * 4;
                *pixel++ = i * 20;
                *pixel++ = 255;
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, 0);
        BOOL ok = [adaptor appendPixelBuffer:buffer withPresentationTime:(CMTime){i,24,1,0}];
        CVPixelBufferRelease(buffer);
        if (!ok) {
            NSLog(@"Video writer error %@", writer.error);
            return 4;
        }
        // Check the input to the encoder as well as the captured timestamps.
        _AVAssetWriterInputState *state = [input valueForKey:@"internal"];
        if (i == 0 && rate > 0 && (state->_frameRate != rate || state->_held))
            return 5;
        if (i == 1 && rate <= 0 && state->_frameRate != 24)
            return 6;
    }
    [input markAsFinished];
    return [writer finishWriting] ? 0 : 7;
}

int main(int argc, char **argv) {
    if (argc != 3)
        return 1;
    @autoreleasepool {
        int status = record([NSString stringWithUTF8String:argv[1]], 30);
        if (!status)
            status = record([NSString stringWithUTF8String:argv[2]], 0);
        if (status)
            return status;
        puts("Video encoder used supplied rate and inferred rate from timestamps");
    }
    return 0;
}
