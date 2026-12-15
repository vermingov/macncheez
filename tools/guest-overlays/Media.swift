// SPDX-License-Identifier: GPL-3.0-or-later
@_exported import GuestMedia

extension CMSampleBuffer {
    public struct Flags: OptionSet {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
    }

    public var numSamples: Int { CMSampleBufferGetNumSamples(self) }
    public var duration: CMTime { CMSampleBufferGetDuration(self) }
    public var presentationTimeStamp: CMTime { CMSampleBufferGetPresentationTimeStamp(self) }
    public var dataBuffer: CMBlockBuffer? { CMSampleBufferGetDataBuffer(self) }
    public var imageBuffer: CVBuffer? { CMSampleBufferGetImageBuffer(self) }
    public var formatDescription: CMFormatDescription? { CMSampleBufferGetFormatDescription(self) }
}

extension CMBlockBuffer {
    public struct Flags: OptionSet {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let assureMemoryNow = Flags(rawValue: 1)
        public static let alwaysCopyData = Flags(rawValue: 2)
        public static let dontOptimizeDepth = Flags(rawValue: 4)
        public static let permitEmptyReference = Flags(rawValue: 8)
    }
}

extension CMFormatDescription {
    public struct MediaType: RawRepresentable, Hashable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let video = MediaType(rawValue: UInt32(kCMMediaType_Video))
        public static let audio = MediaType(rawValue: UInt32(kCMMediaType_Audio))
    }

    public struct MediaSubType: RawRepresentable, Hashable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
    }

    public var mediaType: MediaType {
        MediaType(rawValue: CMFormatDescriptionGetMediaType(self))
    }

    public var mediaSubType: MediaSubType {
        MediaSubType(rawValue: CMFormatDescriptionGetMediaSubType(self))
    }

    public var audioStreamBasicDescription: AudioStreamBasicDescription? {
        CMAudioFormatDescriptionGetStreamBasicDescription(self)?.pointee
    }
}

public protocol CMBlockBufferProtocol {
    var owner: CMBlockBuffer { get }
    var startIndex: Int { get }
    var endIndex: Int { get }
}

extension CMBlockBuffer: CMBlockBufferProtocol {
    public var owner: CMBlockBuffer { self }
    public var startIndex: Int { 0 }
    public var endIndex: Int { CMBlockBufferGetDataLength(self) }

    public struct Slice: CMBlockBufferProtocol {
        public let owner: CMBlockBuffer
        public let startIndex: Int
        public let endIndex: Int
    }
}

private struct BufferFailure: Error {
    let status: OSStatus
}

extension CMBlockBufferProtocol {
    public var dataLength: Int { endIndex - startIndex }

    public subscript(bounds: Range<Int>) -> CMBlockBuffer.Slice {
        precondition(bounds.lowerBound >= startIndex && bounds.upperBound <= endIndex)
        return CMBlockBuffer.Slice(owner: owner, startIndex: bounds.lowerBound,
                                   endIndex: bounds.upperBound)
    }

    public func copyDataBytes(to destination: UnsafeMutableRawBufferPointer) throws {
        guard destination.count >= dataLength else {
            throw BufferFailure(status: OSStatus(kCMBlockBufferBadLengthParameterErr))
        }
        if dataLength == 0 { return }
        let status = CMBlockBufferCopyDataBytes(owner, startIndex, dataLength, destination.baseAddress)
        if status != 0 { throw BufferFailure(status: status) }
    }

    public func replaceDataBytes(with source: UnsafeRawBufferPointer) throws {
        guard source.count == dataLength else {
            throw BufferFailure(status: OSStatus(kCMBlockBufferBadLengthParameterErr))
        }
        if dataLength == 0 { return }
        let status = CMBlockBufferReplaceDataBytes(source.baseAddress, owner, startIndex, dataLength)
        if status != 0 { throw BufferFailure(status: status) }
    }
}

public protocol _CMBlockBufferInitTrampoline {}
extension CMBlockBuffer: _CMBlockBufferInitTrampoline {}
extension _CMBlockBufferInitTrampoline {
    public init(length: Int, allocator: CFAllocator? = nil, range: Range<Int>? = nil,
                flags: CMBlockBuffer.Flags = []) throws {
        guard length > 0 else { throw BufferFailure(status: -12704) }
        let visible = range ?? 0..<length
        guard visible.lowerBound >= 0, visible.upperBound <= length else {
            throw BufferFailure(status: -12704)
        }
        var result: CMBlockBuffer?
        let status = CMBlockBufferCreateWithMemoryBlock(nil, nil, length, allocator, nil, visible.lowerBound,
                                                        visible.count, flags.rawValue, &result)
        guard status == 0, let result else { throw BufferFailure(status: status) }
        self = result as! Self
    }
    public init<T: CMBlockBufferProtocol>(bufferReference source: T, flags: CMBlockBuffer.Flags = []) throws {
        guard source.startIndex >= 0, source.endIndex >= source.startIndex else {
            throw BufferFailure(status: -12704)
        }
        var result: CMBlockBuffer?
        let status = CMBlockBufferCreateWithBufferReference(nil, source.owner, source.startIndex,
                                                           source.dataLength, flags.rawValue, &result)
        guard status == 0, let result else { throw BufferFailure(status: status) }
        self = result as! Self
    }
}
