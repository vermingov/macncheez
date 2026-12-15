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

// _lock is held. Writes { input, packet }; fails the writer and returns NO when the file refuses it.
- (BOOL)_writePacketLocked:(NSArray *)entry
{
	AVAssetWriterInput *input = entry[0];
	AVAWPacket *packet = entry[1];
	AVAWTrackFormat *format = [input _format];
	_AVAssetWriterState *state = STATE(self);
	CMTime start = state->_sessionStarted ? state->_start : kCMTimeZero;
	int64_t pts = CMTimeConvertScale(CMTimeSubtract(packet.pts, start), format.timeScale, kCMTimeRoundingMethod_Default).value;
	int64_t dts = CMTimeConvertScale(CMTimeSubtract(packet.dts, start), format.timeScale, kCMTimeRoundingMethod_Default).value;
	int64_t duration = CMTIME_IS_VALID(packet.duration)
		? CMTimeConvertScale(packet.duration, format.timeScale, kCMTimeRoundingMethod_Default).value : 0;
	if (!AVAWMuxWrite(state->_mux, [input _stream], [packet.data bytes], [packet.data length], pts, dts, duration, packet.keyFrame)
	    || !AVAWAdvanceTracks(self, state->_inputs, input, state->_mux)) {
		[self _failLockedWithMessage:@"A sample could not be written to the file"];
		return NO;
	}
	return YES;
}
