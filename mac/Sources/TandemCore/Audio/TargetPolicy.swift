// Target policy
struct TargetPolicy {
    private static let initial = 60.0
    private static let minimum = 40.0
    private static let maximum = 400.0
    private static let increase = 20.0
    private static let decrease = 5.0
    private static let calmSeconds = 120.0

    private(set) var milliseconds: Double
    private let isAdaptive: Bool
    private var calmFrames = 0

    init(fixed: Double? = nil) {
        milliseconds = fixed ?? Self.initial
        isAdaptive = fixed == nil
    }

    mutating func grow() -> Double {
        calmFrames = 0
        guard isAdaptive else { return 0 }
        let step = min(Self.increase, Self.maximum - milliseconds)
        milliseconds += step
        return step
    }

    mutating func relax(frames: Int, rate: Double) {
        calmFrames += frames
        guard isAdaptive, Double(calmFrames) > rate * Self.calmSeconds, milliseconds > Self.minimum else { return }
        milliseconds -= Self.decrease
        calmFrames = 0
    }
}
