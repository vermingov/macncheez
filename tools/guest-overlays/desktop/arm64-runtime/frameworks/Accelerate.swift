// SPDX-License-Identifier: GPL-3.0-or-later
@_exported import GuestDSP

public protocol AccelerateMutableBuffer {
    associatedtype Element
    mutating func withUnsafeMutableBufferPointer<R>(_ body: (inout UnsafeMutableBufferPointer<Element>) throws -> R) rethrows -> R
}
extension Array: AccelerateMutableBuffer {}
extension UnsafeMutableBufferPointer: AccelerateMutableBuffer {
    public mutating func withUnsafeMutableBufferPointer<R>(_ body: (inout UnsafeMutableBufferPointer<Element>) throws -> R) rethrows -> R {
        try body(&self)
    }
}
public protocol vDSP_FourierTransformable {}
extension DSPSplitComplex: vDSP_FourierTransformable {}

public enum vDSP {
    public enum WindowSequence { case hanningDenormalized, hanningNormalized, hamming, blackman }
    public enum Radix { case radix2 }
    public static func formWindow<B: AccelerateMutableBuffer>(usingSequence sequence: WindowSequence,
        result: inout B, isHalfWindow: Bool = false) where B.Element == Float {
        result.withUnsafeMutableBufferPointer { output in
            let count = output.count
            let limit = isHalfWindow ? (count + 1) / 2 : count
            for i in 0..<limit {
                let x = 2 * Double.pi * Double(i) / Double(count)
                switch sequence {
                case .hanningDenormalized: output[i] = Float(0.5 * (1 - cos(x)))
                case .hanningNormalized: output[i] = Float(0.816496580927726 * (1 - cos(x)))
                case .hamming: output[i] = Float(0.54 - 0.46 * cos(x))
                case .blackman: output[i] = Float(0.42 - 0.5 * cos(x) + 0.08 * cos(2 * x))
                }
            }
        }
    }

    // Packed real transform. Use a private scratch buffer to support aliasing
    // and immutable twiddle tables to allow concurrent calls on one plan.
    public class FFT<T: vDSP_FourierTransformable> {
        private let length: Int
        private let factors: [(Double, Double)]
        public init?(log2n: UInt, radix: Radix, ofType: T.Type) {
            guard log2n > 0 && log2n <= 24 else { return nil }
            let n = 1 << log2n
            length = n
            factors = (0..<(n / 2)).map { i in
                let t = -2 * Double.pi * Double(i) / Double(n)
                return (cos(t), sin(t))
            }
        }
        public func forward(input: DSPSplitComplex, output: inout DSPSplitComplex) {
            var data = [(Double, Double)](repeating: (0,0), count: length)
            var reversed = 0
            for i in 0..<length {
                data[reversed].0 = Double(i % 2 == 0 ? input.realp[i/2] : input.imagp[i/2])
                var bit = length >> 1
                while reversed & bit != 0 { reversed ^= bit; bit >>= 1 }
                reversed ^= bit
            }
            var span = 2
            while span <= length {
                let half = span / 2
                for origin in stride(from: 0, to: length, by: span) {
                    for j in 0..<half {
                        let (c,s) = factors[j * (length / span)]
                        let (a,b) = data[origin+j]
                        let (x,y) = data[origin+j+half]
                        let r = x*c - y*s, i = x*s + y*c
                        data[origin+j] = (a+r,b+i)
                        data[origin+j+half] = (a-r,b-i)
                    }
                }
                span *= 2
            }
            for i in 0..<(length/2) {
                output.realp[i] = Float(2 * data[i].0)
                output.imagp[i] = Float(2 * (i == 0 ? data[length/2].0 : data[i].1))
            }
        }
    }
}
