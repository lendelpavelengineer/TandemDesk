// Stereo frame
public struct StereoFrame: Equatable {
    public var left: Float
    public var right: Float

    public init(left: Float, right: Float) {
        self.left = left
        self.right = right
    }

    public static let silence = StereoFrame(left: 0, right: 0)
}

// Frame ring
final class FrameRing {
    private static let empty = Int.min
    let capacity = 1 << 19
    private let frames: UnsafeMutableBufferPointer<StereoFrame>
    private let positions: UnsafeMutableBufferPointer<Int>

    init() {
        frames = .allocate(capacity: capacity)
        frames.initialize(repeating: .silence)
        positions = .allocate(capacity: capacity)
        positions.initialize(repeating: Self.empty)
    }

    deinit {
        frames.deallocate()
        positions.deallocate()
    }

    subscript(position: Int) -> StereoFrame? {
        get {
            let slot = position & (capacity - 1)
            return positions[slot] == position ? frames[slot] : nil
        }
        set {
            let slot = position & (capacity - 1)
            frames[slot] = newValue ?? .silence
            positions[slot] = newValue == nil ? Self.empty : position
        }
    }

    func contains(_ position: Int) -> Bool {
        positions[position & (capacity - 1)] == position
    }

    func clear() {
        positions.update(repeating: Self.empty)
    }
}
