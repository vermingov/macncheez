/*
 This file is part of Darling.

 Copyright (C) 2026 Darling Developers

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/

- (BOOL)_appendPixelBuffer:(CVPixelBufferRef)pixelBuffer presentationTime:(CMTime)pts duration:(CMTime)duration
{
	if ([STATE(self)->_writer status] != AVAssetWriterStatusWriting || [self _isFinished])
		return NO;
	if (STATE(self)->_width <= 0 || STATE(self)->_height <= 0 || STATE(self)->_codecType == 0) {
		[STATE(self)->_writer _failWithError:AVAWMakeError(AVAWErrorEncoderNotFound,
			@"The video input needs outputSettings with a supported codec (H.264 or HEVC) and a size to encode pixel buffers")];
		return NO;
	}
	// A positive hint supplies rate control without delaying the first frame.
	// Presentation times are always supplied by the caller.
	NSDictionary *props = STATE(self)->_outputSettings[AVVideoCompressionPropertiesKey];
	id hint = props[AVVideoExpectedSourceFrameRateKey];
	double rate = [hint respondsToSelector:@selector(doubleValue)] ? [hint doubleValue] : 0;
	pthread_mutex_lock(&STATE(self)->_lock);
	if (STATE(self)->_session == NULL && STATE(self)->_held == NULL && rate > 0 && __builtin_isfinite(rate)) {
		STATE(self)->_frameRate = rate;
	} else if (STATE(self)->_session == NULL && STATE(self)->_held == NULL) {
		STATE(self)->_held = CVPixelBufferRetain(pixelBuffer);
		STATE(self)->_heldPTS = pts;
		STATE(self)->_heldDuration = duration;
		pthread_mutex_unlock(&STATE(self)->_lock);
		return YES;
	}
	CVPixelBufferRef held = STATE(self)->_held;
	CMTime heldPTS = STATE(self)->_heldPTS, heldDuration = STATE(self)->_heldDuration;
	STATE(self)->_held = NULL;
	if (held != NULL) {
		CMTime step = CMTimeSubtract(pts, heldPTS);
		STATE(self)->_frameRate = CMTIME_IS_NUMERIC(step) && step.value > 0 ? (double)step.timescale / (double)step.value : 0;
	}
	pthread_mutex_unlock(&STATE(self)->_lock);
	if (held != NULL) {
		BOOL ok = [self _encodePixelBuffer:held presentationTime:heldPTS duration:heldDuration];
		CVPixelBufferRelease(held);
		if (!ok)
			return NO;
	}
	return [self _encodePixelBuffer:pixelBuffer presentationTime:pts duration:duration];
}
