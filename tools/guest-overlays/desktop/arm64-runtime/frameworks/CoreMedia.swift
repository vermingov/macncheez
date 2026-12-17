// SPDX-License-Identifier: GPL-3.0-or-later
@_exported import GuestMedia
extension CMSampleBuffer {
    public var dataBuffer: CMBlockBuffer? { CMSampleBufferGetDataBuffer(self) }
}
