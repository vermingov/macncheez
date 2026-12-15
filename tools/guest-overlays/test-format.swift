// SPDX-License-Identifier: GPL-3.0-or-later
import CoreMedia

@_cdecl("checkMediaFormat")
public func checkMediaFormat(_ sample: CMSampleBuffer) -> Int32 {
    guard let description = sample.formatDescription, sample.numSamples == 3,
          sample.duration.value == 3, sample.presentationTimeStamp.value == 47,
          sample.imageBuffer == nil, sample.dataBuffer != nil else { return 9 }
    let kinds: Set<CMFormatDescription.MediaType> = [.video, .audio]
    guard kinds.count == 2, description.mediaType == .video,
          kinds.contains(description.mediaType), description.audioStreamBasicDescription == nil,
          description.mediaSubType.rawValue == 0x61766331 else { return 10 }
    var options: CMBlockBuffer.Flags = [.assureMemoryNow, .alwaysCopyData]
    options.subtract(.alwaysCopyData)
    guard options.rawValue == 1, !options.contains(.permitEmptyReference),
          CMSampleBuffer.Flags(rawValue: 3).intersection(.init(rawValue: 1)).rawValue == 1
        else { return 11 }
    return 0
}

@_cdecl("checkBlock")
public func checkBlock(_ block: CMBlockBuffer) -> Int32 {
    guard block.dataLength == 24 else { return 12 }
    let slice = block[2..<12][4..<7]
    guard slice.owner === block, slice.dataLength == 3 else { return 13 }
    do {
        let bytes: (UInt8, UInt8, UInt8) = (3, 5, 7)
        try withUnsafeBytes(of: bytes) { try slice.replaceDataBytes(with: $0) }
        var copy: (UInt8, UInt8, UInt8) = (0, 0, 0)
        try withUnsafeMutableBytes(of: &copy) { try block[4..<7].copyDataBytes(to: $0) }
        guard bytes == copy else { return 14 }
        try block[24..<24].copyDataBytes(to: .init(start: nil, count: 0))
    } catch { return 15 }
    do {
        try slice.copyDataBytes(to: .init(start: nil, count: 0))
        return 16
    } catch {}
    do {
        try slice.replaceDataBytes(with: .init(start: nil, count: 0))
        return 17
    } catch {}
    return 0
}
