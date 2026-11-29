@testable import TandemCore

// Test signal
enum TestSignal {
    static func value(_ frame: Int) -> Float {
        let hash = UInt32(truncatingIfNeeded: frame) &* 2_654_435_761
        return Float(hash & 0xFFFFFF) / 16_777_216 - 0.5
    }

    static func frame(_ position: Int) -> StereoFrame {
        StereoFrame(left: value(position), right: -value(position) * 0.5)
    }
}

// Buffer helpers
extension JitterBuffer {
    static let packetFrames = 180
    static let renderFrames = 512

    func writePacket(at position: Int, _ frame: (Int) -> StereoFrame) {
        write(at: position, frames: Self.packetFrames) { frame(position + $0) }
    }

    func renderBlock() -> [StereoFrame] {
        var left = [Float](repeating: 0, count: Self.renderFrames)
        var right = [Float](repeating: 0, count: Self.renderFrames)
        left.withUnsafeMutableBufferPointer { leftPointer in
            right.withUnsafeMutableBufferPointer { rightPointer in
                guard let leftBase = leftPointer.baseAddress, let rightBase = rightPointer.baseAddress else { return }
                render(frames: Self.renderFrames, left: leftBase, right: rightBase)
            }
        }
        return zip(left, right).map { StereoFrame(left: $0, right: $1) }
    }
}
