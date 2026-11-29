import Foundation
import Testing
@testable import TandemCore

struct JitterBufferTests {
    @Test(arguments: [48_000, 192_000])
    func playsSamplesUnmodifiedWhenClocksAgree(rate: Int) {
        let buffer = JitterBuffer()
        buffer.reset(rate: Double(rate))
        let total = rate * 10
        var sent = 0
        var output: [StereoFrame] = []
        while sent < total {
            while sent < min(total, output.count + rate * 7 / 100) {
                buffer.writePacket(at: sent, TestSignal.frame)
                sent += JitterBuffer.packetFrames
            }
            output += buffer.renderBlock()
        }
        let settled = JitterBuffer.fadeFrames..<(total - rate / 5)
        #expect(settled.allSatisfy { output[$0] == TestSignal.frame($0) })
        #expect(buffer.statistics.dropouts == 0)
    }

    @Test(arguments: [100.0, 1_000, 6_000, 12_000, 18_000, 20_000])
    func resamplesCleanlyWhileCorrectingDrift(frequency: Double) {
        let rate = 48_000
        let angle = 2 * Double.pi * frequency / Double(rate)
        let buffer = JitterBuffer()
        buffer.reset(rate: Double(rate))
        buffer.setTarget(milliseconds: 60)
        var sent = 0
        var rendered = 0
        var window: [Float] = []
        while rendered < rate * 10 {
            let ahead = rendered == 0 ? 3_000 : rendered + rate * 16 / 100
            while sent < ahead {
                buffer.writePacket(at: sent) { StereoFrame(left: Float(0.5 * sin(angle * Double($0))), right: 0) }
                sent += JitterBuffer.packetFrames
            }
            let block = buffer.renderBlock()
            rendered += block.count
            if rendered > rate * 8 && window.count < 32_768 { window += block.map(\.left) }
        }
        let fit = SineFit(window, angle: angle * 1.0005)
        #expect(buffer.statistics.isCorrecting)
        #expect(fit.signalToNoise > 90)
        #expect(abs(fit.level) < 0.05)
    }

    @Test(arguments: [150.0, -150.0])
    func absorbsClockDriftWithoutDropouts(partsPerMillion: Double) {
        let buffer = JitterBuffer()
        buffer.reset(rate: 48_000)
        var sent = 0
        var rendered = 0
        var fills: [Double] = []
        while rendered < 48_000 * 600 {
            let due = Int(Double(rendered) * (1 + partsPerMillion / 1_000_000)) + 3_000
            while sent < due {
                buffer.writePacket(at: sent) { _ in StereoFrame(left: 0.1, right: 0.1) }
                sent += JitterBuffer.packetFrames
            }
            rendered += buffer.renderBlock().count
            if rendered > 48_000 * 60 && rendered.isMultiple(of: JitterBuffer.renderFrames * 256) {
                fills.append(buffer.statistics.fillMilliseconds)
            }
        }
        let statistics = buffer.statistics
        #expect(statistics.dropouts == 0)
        #expect(statistics.skips == 0)
        #expect(fills.allSatisfy { $0 > 12 && $0 < 100 })
    }

    @Test
    func fadesAroundALostPacketAndRaisesTheTarget() {
        let buffer = JitterBuffer()
        buffer.reset(rate: 48_000)
        let lost = JitterBuffer.packetFrames * 200
        var sent = 0
        var output: [Float] = []
        while sent < 96_000 {
            while sent < min(96_000, output.count + 3_500) {
                if sent != lost { buffer.writePacket(at: sent) { _ in StereoFrame(left: 0.5, right: 0.5) } }
                sent += JitterBuffer.packetFrames
            }
            output += buffer.renderBlock().map(\.left)
        }
        let steps = zip(output, output.dropFirst()).prefix(output.count - 8_000).map { abs($1 - $0) }
        #expect((steps.max() ?? 1) < 0.006)
        #expect(buffer.statistics.dropouts == 1)
        #expect(buffer.statistics.targetMilliseconds == 80)
    }
}

// Sine fit
private struct SineFit {
    let signalToNoise: Double
    let level: Double

    init(_ samples: [Float], angle: Double) {
        var ss = 0.0, cc = 0.0, sc = 0.0, ys = 0.0, yc = 0.0
        for (index, sample) in samples.enumerated() {
            let sine = sin(angle * Double(index)), cosine = cos(angle * Double(index))
            ss += sine * sine
            cc += cosine * cosine
            sc += sine * cosine
            ys += Double(sample) * sine
            yc += Double(sample) * cosine
        }
        let determinant = ss * cc - sc * sc
        let a = (ys * cc - yc * sc) / determinant
        let b = (yc * ss - ys * sc) / determinant
        var error = 0.0, energy = 0.0
        for (index, sample) in samples.enumerated() {
            let model = a * sin(angle * Double(index)) + b * cos(angle * Double(index))
            error += pow(Double(sample) - model, 2)
            energy += model * model
        }
        signalToNoise = 10 * log10(energy / max(error, 1e-30))
        level = 20 * log10((a * a + b * b).squareRoot() / 0.5)
    }
}
