import Foundation

// Sinc interpolator
struct SincInterpolator {
    static let taps = 128
    static let leading = taps / 2 - 1
    static let trailing = taps / 2
    private static let phases = 1024
    private static let beta = 10.0
    private let table: [Float]

    init() {
        let normalization = Self.bessel(Self.beta)
        var table: [Float] = []
        table.reserveCapacity((Self.phases + 1) * Self.taps)
        for phase in 0...Self.phases {
            let fraction = Double(phase) / Double(Self.phases)
            let row = (0..<Self.taps).map { tap -> Double in
                let x = Double(tap - Self.leading) - fraction
                let sinc = abs(x) < 1e-12 ? 1 : sin(.pi * x) / (.pi * x)
                let edge = x / Double(Self.trailing)
                let window = abs(edge) < 1 ? Self.bessel(Self.beta * (1 - edge * edge).squareRoot()) / normalization : 0
                return sinc * window
            }
            let sum = row.reduce(0, +)
            table.append(contentsOf: row.map { Float($0 / sum) })
        }
        self.table = table
    }

    func weights(for fraction: Double, _ body: (_ weight: (Int) -> Float) -> Void) {
        let scaled = fraction * Double(Self.phases)
        let phase = Int(scaled)
        let blend = Float(scaled - Double(phase))
        table.withUnsafeBufferPointer { values in
            let lower = phase * Self.taps
            let upper = lower + Self.taps
            body { tap in values[lower + tap] + (values[upper + tap] - values[lower + tap]) * blend }
        }
    }

    private static func bessel(_ x: Double) -> Double {
        var sum = 1.0
        var term = 1.0
        for k in 1..<40 {
            term *= (x / (2 * Double(k))) * (x / (2 * Double(k)))
            sum += term
        }
        return sum
    }
}
