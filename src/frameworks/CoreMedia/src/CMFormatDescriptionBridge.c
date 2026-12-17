// SPDX-License-Identifier: GPL-3.0-or-later
#include <CoreMedia/CMFormatDescriptionBridge.h>
#include <stdbool.h>

// Opaque flavor identifiers for the ISO base media file family.
const CMImageDescriptionFlavor kCMImageDescriptionFlavor_ISOFamily = CFSTR("ISOFamily");
const CMSoundDescriptionFlavor kCMSoundDescriptionFlavor_ISOFamily = CFSTR("ISOFamily");
#ifdef DARLING_STANDALONE_OVERLAY
// The pinned standalone runtime predates the CoreMedia.c definition.
const CFStringRef kCMMetadataBaseDataType_UTF8 = CFSTR("com.apple.metadata.datatype.UTF-8");
#endif
const CFStringRef kCMSampleBufferAttachmentKey_EndsPreviousSampleDuration =
    CFSTR("EndsPreviousSampleDuration");

typedef struct {
    const uint8_t *bytes;
    size_t count;
} Span;

static unsigned be16(const uint8_t *p) {
    return (unsigned)p[0] << 8 | p[1];
}

static unsigned be32(const uint8_t *p) {
    return be16(p) << 16 | be16(p + 2);
}

static bool advance(Span *span, size_t count) {
    if (count > span->count) return false;
    span->bytes += count;
    span->count -= count;
    return true;
}

// ISO/IEC 14496-12 box framing. An extended size includes its own eight bytes.
static bool box(Span *span, unsigned *tag, Span *payload) {
    if (span->count < 8) return false;
    uint64_t size = be32(span->bytes);
    size_t header = 8;
    *tag = be32(span->bytes + 4);
    if (size == 1) {
        if (span->count < 16) return false;
        size = (uint64_t)be32(span->bytes + 8) << 32 | be32(span->bytes + 12);
        header = 16;
    }
    if (size < header || size > span->count) return false;
    *payload = (Span){span->bytes + header, (size_t)size - header};
    return advance(span, (size_t)size);
}

static OSStatus sampleEntry(Span bytes, CFStringRef flavor, CFStringRef expected,
                            size_t fixed, unsigned *codec, Span *entry) {
    if (!bytes.bytes) return kCMFormatDescriptionBridgeError_InvalidParameter;
    if (flavor && !CFEqual(flavor, expected))
        return kCMFormatDescriptionBridgeError_UnsupportedSampleDescriptionFlavor;
    if (!box(&bytes, codec, entry) || entry->count < fixed)
        return kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription;
    return 0;
}

static bool parameterSets(Span *data, unsigned count) {
    for (unsigned i = 0; i < count; ++i) {
        if (data->count < 2) return false;
        unsigned length = be16(data->bytes);
        if (!length || !advance(data, 2 + length)) return false;
    }
    return true;
}

static bool validConfiguration(Span data, bool hevc) {
    if (data.count < (hevc ? 23u : 7u) || data.bytes[0] != 1) return false;
    if (!hevc) {
        unsigned sps = data.bytes[5] & 31;
        advance(&data, 6);
        if (!parameterSets(&data, sps) || !data.count) return false;
        unsigned pps = data.bytes[0];
        advance(&data, 1);
        return parameterSets(&data, pps);
    }
    unsigned arrays = data.bytes[22];
    advance(&data, 23);
    while (arrays--) {
        if (data.count < 3) return false;
        unsigned count = be16(data.bytes + 1);
        advance(&data, 3);
        if (!parameterSets(&data, count)) return false;
    }
    return true;
}

static CFDictionaryRef singleton(CFAllocatorRef allocator, const void *key, const void *value) {
    return CFDictionaryCreate(allocator, &key, &value, 1,
                              &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
}

OSStatus CMVideoFormatDescriptionCreateFromBigEndianImageDescriptionData(
    CFAllocatorRef allocator, const uint8_t *bytes, size_t size, CFStringEncoding encoding,
    CMImageDescriptionFlavor flavor, CMVideoFormatDescriptionRef *result) {
    (void)encoding; // The numeric fields and codec records do not use the compressor name.
    if (!result) return kCMFormatDescriptionBridgeError_InvalidParameter;
    *result = NULL;
    unsigned codec;
    Span entry;
    OSStatus status = sampleEntry((Span){bytes, size}, flavor, kCMImageDescriptionFlavor_ISOFamily,
                                  78, &codec, &entry);
    if (status) return status;
    bool hevc = codec == 'hvc1' || codec == 'hev1';
    if (!hevc && codec != 'avc1' && codec != 'avc3')
        return kCMFormatDescriptionBridgeError_IncompatibleFormatDescription;
    unsigned width = be16(entry.bytes + 24), height = be16(entry.bytes + 26);
    if (!width || !height)
        return kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription;
    advance(&entry, 78);
    Span record = {0};
    while (entry.count) {
        unsigned tag;
        Span atom;
        if (!box(&entry, &tag, &atom))
            return kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription;
        if (tag == (hevc ? 'hvcC' : 'avcC')) {
            if (record.bytes || !validConfiguration(atom, hevc))
                return kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription;
            record = atom;
        }
    }
    if (!record.bytes || record.count > __LONG_MAX__)
        return kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription;
    CFDataRef data = CFDataCreate(allocator, record.bytes, (long)record.count);
    if (!data) return kCMFormatDescriptionBridgeError_AllocationFailed;
    CFDictionaryRef atoms = singleton(allocator, hevc ? CFSTR("hvcC") : CFSTR("avcC"), data);
    CFRelease(data);
    if (!atoms) return kCMFormatDescriptionBridgeError_AllocationFailed;
    CFDictionaryRef values = singleton(allocator, kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms, atoms);
    CFRelease(atoms);
    if (!values) return kCMFormatDescriptionBridgeError_AllocationFailed;
    status = CMVideoFormatDescriptionCreate(allocator, codec, width, height, values, result);
    CFRelease(values);
    return status;
}

// An MPEG-4 descriptor length uses one to four groups of seven bits.
static bool descriptor(Span *parent, unsigned expected, Span *payload) {
    if (!parent->count || parent->bytes[0] != expected) return false;
    advance(parent, 1);
    size_t size = 0;
    for (unsigned i = 0; i < 4 && parent->count; ++i) {
        unsigned byte = parent->bytes[0];
        advance(parent, 1);
        size = (size << 7) | (byte & 127);
        if (!(byte & 128)) {
            *payload = (Span){parent->bytes, size};
            return advance(parent, size);
        }
    }
    return false;
}

static OSStatus audioSpecificConfig(Span cookie, AudioStreamBasicDescription *asbd) {
    Span es, decoder, config;
    const OSStatus malformed = kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription;
    if (!descriptor(&cookie, 3, &es) || es.count < 3) return malformed;
    unsigned flags = es.bytes[2];
    advance(&es, 3);
    if ((flags & 128) && !advance(&es, 2)) return malformed;
    if ((flags & 64) && (!es.count || !advance(&es, 1 + es.bytes[0]))) return malformed;
    if ((flags & 32) && !advance(&es, 2)) return malformed;
    if (!descriptor(&es, 4, &decoder) || decoder.count < 13) return malformed;
    if (decoder.bytes[0] != 0x40 || (decoder.bytes[1] >> 2) != 5)
        return kCMFormatDescriptionBridgeError_IncompatibleFormatDescription;
    advance(&decoder, 13);
    if (!descriptor(&decoder, 5, &config) || config.count < 2) return malformed;
    unsigned bits = be16(config.bytes);
    unsigned object = bits >> 11, frequency = (bits >> 7) & 15, channels = (bits >> 3) & 15;
    static const unsigned rates[] = {96000, 88200, 64000, 48000, 44100, 32000, 24000,
                                     22050, 16000, 12000, 11025, 8000, 7350};
    // AAC-LC with a standard frequency and an explicit channel configuration.
    if (object != 2 || frequency >= sizeof(rates)/sizeof(rates[0]) || !channels || channels > 7)
        return kCMFormatDescriptionBridgeError_IncompatibleFormatDescription;
    asbd->mFormatID = 'aac ';
    asbd->mFormatFlags = object;
    asbd->mSampleRate = rates[frequency];
    asbd->mFramesPerPacket = bits & 4 ? 960 : 1024;
    asbd->mChannelsPerFrame = channels == 7 ? 8 : channels;
    return 0;
}

OSStatus CMAudioFormatDescriptionCreateFromBigEndianSoundDescriptionData(
    CFAllocatorRef allocator, const uint8_t *bytes, size_t size, CMSoundDescriptionFlavor flavor,
    CMAudioFormatDescriptionRef *result) {
    if (!result) return kCMFormatDescriptionBridgeError_InvalidParameter;
    *result = NULL;
    unsigned codec;
    Span entry;
    OSStatus status = sampleEntry((Span){bytes, size}, flavor, kCMSoundDescriptionFlavor_ISOFamily,
                                  28, &codec, &entry);
    if (status) return status;
    if (codec != 'mp4a' || be16(entry.bytes + 8) != 0)
        return kCMFormatDescriptionBridgeError_IncompatibleFormatDescription;
    advance(&entry, 28);
    Span cookie = {0};
    while (entry.count) {
        unsigned tag;
        Span atom;
        if (!box(&entry, &tag, &atom))
            return kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription;
        if (tag == 'esds') {
            if (cookie.bytes || !advance(&atom, 4))
                return kCMFormatDescriptionBridgeError_InvalidSerializedSampleDescription;
            cookie = atom;
        }
    }
    AudioStreamBasicDescription asbd = {0};
    status = audioSpecificConfig(cookie, &asbd);
    if (status) return status;
    return CMAudioFormatDescriptionCreate(allocator, &asbd, 0, NULL, cookie.count,
                                          cookie.bytes, NULL, result);
}
