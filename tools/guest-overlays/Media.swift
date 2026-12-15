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

private func requireStatus(_ status: OSStatus) throws {
    if status != 0 { throw BufferFailure(status: status) }
}

public protocol _CMFormatDescriptionInitTrampoline {}
extension CMFormatDescription: _CMFormatDescriptionInitTrampoline {}
extension _CMFormatDescriptionInitTrampoline {
    public init(imageBuffer: CVBuffer) throws {
        var result: CMFormatDescription?
        try requireStatus(CMVideoFormatDescriptionCreateForImageBuffer(nil, imageBuffer, &result))
        self = result! as! Self
    }
}

public protocol _CMSampleBufferInitTrampoline {}
extension CMSampleBuffer: _CMSampleBufferInitTrampoline {}
extension _CMSampleBufferInitTrampoline {
    public init(dataBuffer: CMBlockBuffer?, formatDescription: CMFormatDescription?, numSamples: Int,
                sampleTimings: [CMSampleTimingInfo], sampleSizes: [Int]) throws {
        try self.init(dataBuffer: dataBuffer, dataReady: true, formatDescription: formatDescription,
                      numSamples: numSamples, sampleTimings: sampleTimings, sampleSizes: sampleSizes,
                      makeDataReadyHandler: { _ in 0 })
    }

    public init(dataBuffer: CMBlockBuffer?, dataReady: Bool = false, formatDescription: CMFormatDescription?,
                numSamples: Int, sampleTimings: [CMSampleTimingInfo], sampleSizes: [Int],
                makeDataReadyHandler: @escaping (CMSampleBuffer) -> OSStatus) throws {
        guard numSamples >= 0, !sampleSizes.contains(where: { $0 < 0 }) else {
            throw BufferFailure(status: -12738)
        }
        var result: CMSampleBuffer?
        try requireStatus(sampleCreateWithHandler(dataBuffer, dataReady ? 1 : 0, formatDescription,
            numSamples, sampleTimings.count, sampleTimings, sampleSizes.count, sampleSizes,
            makeDataReadyHandler, &result))
        self = result! as! Self
    }

    public init(imageBuffer: CVBuffer, formatDescription: CMFormatDescription,
                sampleTiming: CMSampleTimingInfo) throws {
        var result: CMSampleBuffer?
        var time = sampleTiming
        try requireStatus(CMSampleBufferCreateReadyWithImageBuffer(nil, imageBuffer, formatDescription, &time, &result))
        self = result! as! Self
    }

    public init(copying sampleBuffer: CMSampleBuffer, withNewTiming sampleTimings: [CMSampleTimingInfo]) throws {
        var result: CMSampleBuffer?
        try requireStatus(CMSampleBufferCreateCopyWithNewTiming(nil, sampleBuffer, sampleTimings.count,
                                                               sampleTimings, &result))
        self = result! as! Self
    }
}

extension CMSampleBuffer {
    public var isValid: Bool { CMSampleBufferIsValid(self) != 0 }
    public enum DataReadiness {
        case notReady, ready, failed(OSStatus)
    }
    public func setDataReadiness(_ newValue: DataReadiness) throws {
        switch newValue {
        case .ready: try requireStatus(CMSampleBufferSetDataReady(self))
        case .failed(let status): try requireStatus(CMSampleBufferSetDataFailed(self, status))
        case .notReady: try requireStatus(sampleResetReady(self))
        }
    }

    public struct PerSampleAttachmentsDictionary {
        public struct Key: Hashable {
            fileprivate init() {}
            public static var notSync: Self { Self() }
        }
        fileprivate var flag: Bool?
        public subscript(key: Key) -> Any? {
            get { flag }
            set { flag = newValue as? Bool }
        }
    }

    public struct SampleAttachmentsArray: Collection {
        fileprivate let source: CMSampleBuffer
        public var startIndex: Int { 0 }
        public var endIndex: Int { source.numSamples }
        public func index(after i: Int) -> Int { i + 1 }
        public subscript(i: Int) -> PerSampleAttachmentsDictionary {
            get {
                precondition(indices.contains(i))
                let flag = sampleReadSyncFlag(source, i)
                return PerSampleAttachmentsDictionary(flag: flag < 0 ? nil : flag != 0)
            }
            set {
                precondition(indices.contains(i))
                sampleWriteSyncFlag(source, i, newValue.flag.map { $0 ? 1 : 0 } ?? -1)
            }
        }
    }
    public var sampleAttachments: SampleAttachmentsArray {
        get { SampleAttachmentsArray(source: self) }
        set {
            if newValue.source === self { return }
            precondition(newValue.count == numSamples)
            var target = SampleAttachmentsArray(source: self)
            for i in newValue.indices { target[i] = newValue[i] }
        }
    }
}

import CoreAudio
import Foundation

extension CMSampleBuffer {
    public func setDataBuffer(fromAudioBufferList list: UnsafePointer<AudioBufferList>,
                              blockBufferMemoryAllocator: CFAllocator? = nil, flags: Flags = []) throws {
        try requireStatus(CMSampleBufferSetDataBufferFromAudioBufferList(self, nil,
                                                                         blockBufferMemoryAllocator,
                                                                         flags.rawValue, list))
    }
    public func copyPCMData(fromRange range: Range<Int>, into list: UnsafeMutablePointer<AudioBufferList>) throws {
        guard range.lowerBound >= 0, let start = Int32(exactly: range.lowerBound),
              let count = Int32(exactly: range.count) else { throw BufferFailure(status: -12734) }
        try requireStatus(CMSampleBufferCopyPCMDataIntoAudioBufferList(self, start, count, list))
    }
}

extension CMFormatDescription {
    public var magicCookie: Data? {
        var size = 0
        guard let bytes = CMAudioFormatDescriptionGetMagicCookie(self, &size), size > 0 else { return nil }
        return Data(bytes: bytes, count: size)
    }
    public var audioChannelLayout: ManagedAudioChannelLayout? {
        var size = 0
        guard let layout = CMAudioFormatDescriptionGetChannelLayout(self, &size),
              size >= 12 else { return nil }
        let count = Int(layout.pointee.mNumberChannelDescriptions)
        let bytes = 12 + count * MemoryLayout<AudioChannelDescription>.stride
        guard bytes <= size else { return nil }
        var copy = ManagedAudioChannelLayout(maximumDescriptions: max(1, count))
        copy.withUnsafeMutablePointer {
            UnsafeMutableRawPointer($0).copyMemory(from: layout, byteCount: bytes)
        }
        return copy
    }
}
