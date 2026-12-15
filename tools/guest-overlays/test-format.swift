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
    do {
        let temporary = try CMBlockBuffer(length: 12, range: 2..<10)
        guard temporary.dataLength == 8 else { return 21 }
        let shared = try CMBlockBuffer(bufferReference: temporary[1..<4])
        let content: [UInt8] = [9, 8, 7]
        try content.withUnsafeBytes { try shared.replaceDataBytes(with: $0) }
        let separate = try CMBlockBuffer(bufferReference: shared, flags: .alwaysCopyData)
        let updated: [UInt8] = [7, 8, 9]
        try updated.withUnsafeBytes { try temporary[1..<4].replaceDataBytes(with: $0) }
        var copy: [UInt8] = [0, 0, 0]
        try copy.withUnsafeMutableBytes { try shared.copyDataBytes(to: $0) }
        guard copy == updated else { return 22 }
        try copy.withUnsafeMutableBytes { try separate.copyDataBytes(to: $0) }
        guard copy == content else { return 23 }
        let empty = try CMBlockBuffer(bufferReference: shared[1..<1], flags: .permitEmptyReference)
        guard empty.dataLength == 0 else { return 24 }
    } catch { return 25 }
    do {
        _ = try CMBlockBuffer(length: 1, range: 0..<2)
        return 26
    } catch {}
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

@_cdecl("checkSamples")
public func checkSamples(_ pixel: CVBuffer) -> Int32 {
    let duration = CMTime(value: 1, timescale: 30, flags: 1, epoch: 0)
    var timing = CMSampleTimingInfo(duration: duration, presentationTimeStamp: duration, decodeTimeStamp: CMTime())
    do {
        let video = try CMFormatDescription(imageBuffer: pixel)
        let frame = try CMSampleBuffer(imageBuffer: pixel, formatDescription: video, sampleTiming: timing)
        guard frame.imageBuffer === pixel && frame.isValid else { return 31 }
        let block = try CMBlockBuffer(length: 12, flags: .assureMemoryNow)
        let sample = try CMSampleBuffer(dataBuffer: block, formatDescription: nil, numSamples: 3,
                                        sampleTimings: [timing], sampleSizes: [4])
        guard sample.sampleAttachments.count == 3, sample.sampleAttachments[0][.notSync] == nil else { return 32 }
        sample.sampleAttachments[1][.notSync] = true
        timing.presentationTimeStamp.value = 6
        let copy = try CMSampleBuffer(copying: sample, withNewTiming: [timing])
        guard copy.presentationTimeStamp.value == 6, copy.duration.value == 3, copy.dataBuffer === block,
              copy.sampleAttachments[1][.notSync] as? Bool == true else { return 33 }
        copy.sampleAttachments[1][.notSync] = false
        guard sample.sampleAttachments[1][.notSync] as? Bool == true,
              copy.sampleAttachments[1][.notSync] as? Bool == false else { return 34 }
        copy.sampleAttachments[1][.notSync] = nil
        guard copy.sampleAttachments[1][.notSync] == nil else { return 35 }
        var requests = 0
        let delayed = try CMSampleBuffer(dataBuffer: nil, formatDescription: nil, numSamples: 1,
                                         sampleTimings: [timing], sampleSizes: [12]) { target in
            requests += 1
            return CMSampleBufferSetDataBuffer(target, block)
        }
        guard requests == 0, CMSampleBufferDataIsReady(delayed) == 0,
              CMSampleBufferMakeDataReady(delayed) == 0, CMSampleBufferMakeDataReady(delayed) == 0,
              requests == 1, delayed.dataBuffer === block else { return 36 }
        try delayed.setDataReadiness(.ready)
        guard CMSampleBufferInvalidate(delayed) == 0, !delayed.isValid,
              CMSampleBufferMakeDataReady(delayed) == -12744 else { return 37 }
        try sample.setDataReadiness(.failed(-11))
        var error: Int32 = 0
        guard CMSampleBufferHasDataFailed(sample, &error) != 0, error == -11 else { return 38 }
        return 0
    } catch { return 39 }
}

import Foundation
import CoreAudio

@_cdecl("checkPCM")
public func checkPCM(_ format: CMFormatDescription, _ input: UnsafePointer<AudioBufferList>,
                     _ output: UnsafeMutablePointer<AudioBufferList>) -> Int32 {
    guard let cookie = format.magicCookie,
          cookie.withUnsafeBytes({ Array($0) == [0x12, 0x10, 0x34] }),
          let layout = format.audioChannelLayout, layout.numberOfChannels == 2,
          layout.tag == 0x650002 else { return 41 }
    do {
        let sample = try CMSampleBuffer(dataBuffer: nil, formatDescription: format, numSamples: 4,
                                        sampleTimings: [], sampleSizes: []) { _ in -1 }
        try sample.setDataBuffer(fromAudioBufferList: input)
        try sample.setDataReadiness(.ready)
        try sample.copyPCMData(fromRange: 1..<3, into: output)
        do {
            try sample.copyPCMData(fromRange: 2..<5, into: output)
            return 42
        } catch {}
        do {
            try sample.setDataBuffer(fromAudioBufferList: input)
            return 43
        } catch {}
    } catch { return 44 }
    return 0
}
