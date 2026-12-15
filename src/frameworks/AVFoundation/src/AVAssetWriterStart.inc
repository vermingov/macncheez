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

- (BOOL)startWriting
{
	pthread_mutex_lock(&STATE(self)->_lock);
	if (STATE(self)->_status != AVAssetWriterStatusUnknown) {
		pthread_mutex_unlock(&STATE(self)->_lock);
		return NO;
	}
	char message[256] = "";
	STATE(self)->_mux = AVAWMuxCreate([[STATE(self)->_url path] fileSystemRepresentation],
		[STATE(self)->_fileType isEqualToString:AVFileTypeQuickTimeMovie] ? AVAWMuxMOV : AVAWMuxMP4, message, sizeof(message));
	if (STATE(self)->_mux == NULL) {
		STATE(self)->_status = AVAssetWriterStatusFailed;
		STATE(self)->_error = [AVAWMakeError(AVAWErrorUnknown, [NSString stringWithUTF8String:message]) retain];
		pthread_mutex_unlock(&STATE(self)->_lock);
		return NO;
	}
	if (!AVAWWriteMetadata(STATE(self)->_mux, STATE(self)->_metadata)) {
		[self _failLockedWithMessage:@"Cannot write file metadata"];
		pthread_mutex_unlock(&STATE(self)->_lock);
		return NO;
	}
	STATE(self)->_status = AVAssetWriterStatusWriting;
	pthread_mutex_unlock(&STATE(self)->_lock);
	return YES;
}
