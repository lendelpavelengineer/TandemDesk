import os

// Buffer statistics
public struct BufferStatistics: Equatable {
    public var fillMilliseconds = 0.0
    public var targetMilliseconds = 0.0
    public var dropouts = 0
    public var skips = 0
    public var isCorrecting = false
}

// Jitter buffer
public final class JitterBuffer: @unchecked Sendable {
    static let fadeFrames = 128
    private static let lookahead = fadeFrames + SincInterpolator.trailing
    private static let correctionStep = 0.0005

    private let lock = OSAllocatedUnfairLock()
    private let ring = FrameRing()
    private let interpolator = SincInterpolator()
    private var target = TargetPolicy()
    private var rate = 48_000.0
    private var readPosition = 0.0
    private var writeEnd = 0
    private var firstPosition = 0
    private var verifiedEnd = 0
    private var gain: Float = 0
    private var isBuffering = true
    private var isStarted = false
    private var isCorrecting = false
    private var isInGap = false
    private var smoothedFill = 0.0
    private var holdFrames = 0
    private var starvation: (writeEnd: Int, frames: Int)?
    private var dropouts = 0
    private var skips = 0

    public init() {}

    public func reset(rate: Double) {
        lock.withLockUnchecked {
            self.rate = rate
            ring.clear()
            writeEnd = 0
            restart(at: 0)
        }
    }

    public func setTarget(milliseconds: Double?) {
        lock.withLockUnchecked {
            target = TargetPolicy(fixed: milliseconds)
            isBuffering = true
        }
    }

    public var playbackPosition: Int {
        lock.withLockUnchecked { isStarted ? Int(readPosition) : firstPosition }
    }

    public var statistics: BufferStatistics {
        lock.withLockUnchecked {
            let position = isStarted ? readPosition : Double(firstPosition)
            return BufferStatistics(fillMilliseconds: max(0, Double(writeEnd) - position) / rate * 1000,
                                    targetMilliseconds: target.milliseconds,
                                    dropouts: dropouts, skips: skips, isCorrecting: isCorrecting)
        }
    }

    public func write(at position: Int, frames: Int, _ frame: (Int) -> StereoFrame) {
        lock.withLockUnchecked {
            let isDisjoint = position > writeEnd + ring.capacity / 2 || position + ring.capacity / 2 < writeEnd
            if writeEnd == 0 || isDisjoint {
                ring.clear()
                writeEnd = position
                restart(at: position)
            }
            if isStarted && position + frames <= Int(readPosition) { return }
            for offset in 0..<frames { ring[position + offset] = frame(offset) }
            writeEnd = max(writeEnd, position + frames)
        }
    }

    public func render(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        left.update(repeating: 0, count: frames)
        right.update(repeating: 0, count: frames)
        lock.withLockUnchecked {
            let targetFrames = max(target.milliseconds / 1000 * rate, Double(frames + Self.lookahead * 2))
            if isBuffering && !finishBuffering(frames, targetFrames) { return }
            skipExcess(targetFrames)
            smoothedFill += (Double(writeEnd) - readPosition - smoothedFill) * 0.005
            guard let offset = absorbDrift(frames, targetFrames) else { return }
            if offset > rate * 0.015 || offset < -rate * 0.008 { isCorrecting = true }
            play(frames, left, right, offset: offset)
            target.relax(frames: frames, rate: rate)
        }
    }

    private func finishBuffering(_ frames: Int, _ targetFrames: Double) -> Bool {
        noteStarvation(frames)
        let available = Double(writeEnd) - (isStarted ? readPosition : Double(firstPosition))
        if writeEnd == 0 || available < targetFrames { return false }
        if !isStarted {
            isStarted = true
            let latest = (Double(writeEnd) - targetFrames).rounded(.down)
            readPosition = latest - Double(firstPosition) > rate * 0.03 ? latest : Double(firstPosition)
            verifiedEnd = Int(readPosition)
        }
        isBuffering = false
        smoothedFill = targetFrames
        gain = 0
        return true
    }

    private func noteStarvation(_ frames: Int) {
        guard let current = starvation else { return }
        if writeEnd > current.writeEnd {
            if Double(current.frames) < rate * 0.3 {
                dropouts += 1
                grow()
            }
            starvation = nil
        } else {
            starvation = (current.writeEnd, current.frames + frames)
        }
    }

    private func skipExcess(_ targetFrames: Double) {
        guard Double(writeEnd) - readPosition > targetFrames + rate * 0.25 else { return }
        skips += 1
        readPosition = (Double(writeEnd) - targetFrames).rounded(.down)
        verifiedEnd = Int(readPosition)
        smoothedFill = targetFrames
        gain = 0
    }

    private func absorbDrift(_ frames: Int, _ targetFrames: Double) -> Double? {
        let offset = smoothedFill - targetFrames
        guard abs(offset) > rate * 0.005, gain == 1, isSilent(from: Int(readPosition), count: frames * 2) else { return offset }
        if offset < 0 {
            smoothedFill += Double(frames)
            return nil
        }
        let jump = Double(min(Int(offset), frames))
        readPosition += jump
        smoothedFill -= jump
        return offset - jump
    }

    private func play(_ frames: Int, _ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, offset: Double) {
        let isSettling = abs(offset) < rate * 0.002
        var step = isCorrecting ? 1 + (offset > 0 ? Self.correctionStep : -Self.correctionStep) : 1
        for index in 0..<frames {
            if holdFrames > 0 {
                holdFrames -= 1
                continue
            }
            let base = Int(readPosition)
            if base + SincInterpolator.trailing + 1 >= writeEnd {
                starve()
                return
            }
            if trackGap(at: base) { continue }
            updateGain(at: base)
            let frame = sample(base, fraction: readPosition - Double(base))
            left[index] = frame.left * gain
            right[index] = frame.right * gain
            readPosition += step
            if isCorrecting && isSettling && abs(readPosition - readPosition.rounded()) <= Self.correctionStep {
                readPosition.round()
                step = 1
                isCorrecting = false
            }
        }
    }

    private func starve() {
        isBuffering = true
        starvation = (writeEnd, 0)
        gain = 0
    }

    private func trackGap(at base: Int) -> Bool {
        if !ring.contains(base) {
            if !isInGap { dropouts += 1 }
            isInGap = true
            return false
        }
        guard isInGap else { return false }
        isInGap = false
        holdFrames = Int(grow() / 1000 * rate)
        if holdFrames == 0 { return false }
        gain = 0
        return true
    }

    private func updateGain(at base: Int) {
        verifiedEnd = max(verifiedEnd, base)
        while verifiedEnd <= base + Self.lookahead && ring.contains(verifiedEnd) { verifiedEnd += 1 }
        let change = 1 / Float(Self.fadeFrames)
        gain = verifiedEnd > base + Self.lookahead ? min(1, gain + change) : max(0, gain - change)
    }

    private func sample(_ base: Int, fraction: Double) -> StereoFrame {
        if fraction == 0 { return ring[base] ?? .silence }
        var result = StereoFrame.silence
        interpolator.weights(for: fraction) { weight in
            for tap in 0..<SincInterpolator.taps {
                guard let frame = ring[base - SincInterpolator.leading + tap] else { continue }
                let value = weight(tap)
                result.left += frame.left * value
                result.right += frame.right * value
            }
        }
        return result
    }

    @discardableResult
    private func grow() -> Double {
        let step = target.grow()
        smoothedFill += step / 1000 * rate
        return step
    }

    private func isSilent(from start: Int, count: Int) -> Bool {
        if start + count + Self.lookahead >= writeEnd { return false }
        return (start - SincInterpolator.leading..<start + count).allSatisfy { ring[$0] == .silence }
    }

    private func restart(at position: Int) {
        firstPosition = position
        readPosition = Double(position)
        verifiedEnd = position
        isBuffering = true
        isStarted = false
        isCorrecting = false
        isInGap = false
        starvation = nil
        holdFrames = 0
        gain = 0
    }
}
