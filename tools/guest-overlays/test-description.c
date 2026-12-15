// SPDX-License-Identifier: GPL-3.0-or-later
#include <CoreMedia/CMFormatDescriptionBridge.h>
extern int open(const char *, int, ...), close(int), puts(const char *);
extern long read(int, void *, size_t);
typedef struct { int width, height; } Dimensions;
extern Dimensions CMVideoFormatDescriptionGetDimensions(CMFormatDescriptionRef);
extern OSStatus CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
    CMFormatDescriptionRef, size_t, const uint8_t **, size_t *, size_t *, int *);
extern const void *kCFBooleanTrue;
extern void CMSetAttachment(const void *, const void *, const void *, unsigned);
extern const void *CMGetAttachment(const void *, const void *, unsigned *);
extern int CMSampleBufferCreateReady(const void *, CMBlockBufferRef, CMFormatDescriptionRef,
                                     long, long, const void *, long, const size_t *, CMSampleBufferRef *);
extern const CFStringRef kCMSampleBufferAttachmentKey_EndsPreviousSampleDuration;
extern const CFStringRef kCMMetadataBaseDataType_UTF8;

static int decode(const uint8_t *data, size_t len, bool video, CMFormatDescriptionRef *out) {
    return video ? CMVideoFormatDescriptionCreateFromBigEndianImageDescriptionData(
        NULL, data, len, 0x08000100, kCMImageDescriptionFlavor_ISOFamily, out)
        : CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionData(
        NULL, data, len, kCMSoundDescriptionFlavor_ISOFamily, out);
}

int main(int argc, char **argv) {
    if (argc != 3) return 1;
    bool video = argv[1][0] == 'v';
    uint8_t data[65536];
    int fd = open(argv[2], 0);
    if (fd < 0) return 2;
    long len = read(fd, data, sizeof(data));
    close(fd);
    if (len <= 0 || len == sizeof(data)) return 3;
    CMFormatDescriptionRef desc = NULL;
    if (decode(data, len, video, &desc) || !desc) return 4;
    if (video) {
        Dimensions d = CMVideoFormatDescriptionGetDimensions(desc);
        if (d.width != 64 || d.height != 64 || CMFormatDescriptionGetMediaSubType(desc) != 'avc1')
            return 5;
        for (size_t i = 0; i < 2; ++i) {
            const uint8_t *nal;
            size_t bytes, count;
            int width;
            if (CMVideoFormatDescriptionGetH264ParameterSetAtIndex(desc, i, &nal, &bytes, &count, &width) ||
                !bytes || count != 2 || width != 4 || (nal[0] & 31) != 7 + i) return 6;
        }
    } else {
        const AudioStreamBasicDescription *asbd = CMAudioFormatDescriptionGetStreamBasicDescription(desc);
        size_t bytes = 0;
        const uint8_t *cookie = CMAudioFormatDescriptionGetMagicCookie(desc, &bytes);
        if (!asbd || asbd->mSampleRate != 48000 || asbd->mFormatID != 'aac ' ||
            asbd->mChannelsPerFrame != 1 || asbd->mFramesPerPacket != 1024 ||
            !cookie || bytes < 5 || cookie[0] != 3) return 7;
    }
    CFRelease(desc);
    for (long size = 0; size < len; ++size) {
        if (decode(data, size, video, &desc) != kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription ||
            desc) return 8;
    }
    if (decode(data, len, video, NULL) != kCMFormatDescriptionBridgeError_InvalidParameter) return 9;
    data[video ? 86 : 36] = 0x7f;
    if (decode(data, len, video, &desc) != kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription ||
        desc) return 10;
    CMSampleBufferRef marker = NULL;
    if (CMSampleBufferCreateReady(NULL, NULL, NULL, 0, 0, NULL, 0, NULL, &marker)) return 11;
    unsigned mode = 0;
    CMSetAttachment(marker, kCMSampleBufferAttachmentKey_EndsPreviousSampleDuration, kCFBooleanTrue, 1);
    if (CMGetAttachment(marker, kCMSampleBufferAttachmentKey_EndsPreviousSampleDuration, &mode) !=
        kCFBooleanTrue || mode != 1 || !kCMMetadataBaseDataType_UTF8) return 12;
    CFRelease(marker);
    puts(video ? "Read H.264 dimensions, SPS and PPS from MP4" : "Read AAC sample rate, channels and cookie from MP4");
    return 0;
}
