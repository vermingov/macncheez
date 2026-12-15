// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
struct opaqueCMSampleBuffer {
	CFRuntimeBase base;
	CMBlockBufferRef dataBuffer;
	CVImageBufferRef imageBuffer;
	CMFormatDescriptionRef formatDescription;
	CMItemCount numSamples;
	CMSampleTimingInfo *timing;
	CMItemCount numTiming;
	size_t *sizes;
	CMItemCount numSizes;
	CFMutableArrayRef attachments;
	Boolean dataReady;
	/* Use the padding before the callback to preserve the published build's layout. */
	Boolean invalidated;
	OSStatus dataError;
	CMSampleBufferMakeDataReadyCallback makeDataReady;
	void *makeDataReadyRefcon;
	CMAttachmentStore bearerAttachments;
};
