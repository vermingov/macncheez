// SPDX-License-Identifier: GPL-3.0-or-later
#import "FoundationABI.h"
#import "SampleABI.h"
#import "CMSampleState.h"

typedef OSStatus (^ReadyHandler)(CMSampleBufferRef);
@interface DarlingSampleHandler : NSObject
@property(copy) ReadyHandler handler;
@end
@implementation DarlingSampleHandler
@end

// The buffer's local attachment store owns the escaping Swift callback.
// Looking it up on use also handles removal or copying of attachments.
static NSString *const readyKey = @"org.darlinghq.coremedia.makeDataReady";
static OSStatus invokeReady(CMSampleBufferRef sample, void *unused) {
    DarlingSampleHandler *box = (__bridge id)CMGetAttachment(sample, (__bridge CFTypeRef)readyKey, NULL);
    ReadyHandler handler = box.handler;
    return handler ? handler(sample) : kCMSampleBufferError_BufferNotReady;
}

OSStatus sampleCreateWithHandler(CMBlockBufferRef data, Boolean ready, CMFormatDescriptionRef format,
    long count, long numTimes, const CMSampleTimingInfo *times, long numSizes, const size_t *sizes,
    ReadyHandler handler, CMSampleBufferRef *out) {
    OSStatus status = CMSampleBufferCreate(NULL, data, ready, handler ? invokeReady : NULL, NULL,
        format, count, numTimes, times, numSizes, sizes, out);
    if (!status && !ready && handler) {
        DarlingSampleHandler *box = [DarlingSampleHandler new];
        box.handler = handler;
        CMSetAttachment(*out, (__bridge CFTypeRef)readyKey, (__bridge CFTypeRef)box, 0);
    }
    return status;
}

OSStatus sampleResetReady(CMSampleBufferRef sample) {
    if (!CMSampleBufferIsValid(sample)) return kCMSampleBufferError_Invalidated;
    if (sample->dataError || sample->dataReady) return kCMSampleBufferError_BufferNotReady;
    return 0;
}

static CFMutableDictionaryRef sampleEntry(CMSampleBufferRef sample, long index, Boolean create) {
    if (index < 0 || index >= CMSampleBufferGetNumSamples(sample)) return NULL;
    CFArrayRef entries = CMSampleBufferGetSampleAttachmentsArray(sample, create);
    return entries ? (CFMutableDictionaryRef)CFArrayGetValueAtIndex(entries, index) : NULL;
}

int sampleReadSyncFlag(CMSampleBufferRef sample, long index) {
    CFMutableDictionaryRef dict = sampleEntry(sample, index, 0);
    CFTypeRef value = dict ? CFDictionaryGetValue(dict, kCMSampleAttachmentKey_NotSync) : NULL;
    return value == kCFBooleanTrue ? 1 : value == kCFBooleanFalse ? 0 : -1;
}
void sampleWriteSyncFlag(CMSampleBufferRef sample, long index, int flag) {
    CFMutableDictionaryRef dict = sampleEntry(sample, index, flag >= 0);
    if (!dict) return;
    if (flag < 0) CFDictionaryRemoveValue(dict, kCMSampleAttachmentKey_NotSync);
    else CFDictionarySetValue(dict, kCMSampleAttachmentKey_NotSync, flag ? kCFBooleanTrue : kCFBooleanFalse);
}
