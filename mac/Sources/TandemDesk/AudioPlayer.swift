import AVFoundation
import os
import TandemCore

// Audio player
final class AudioPlayer {
    private static let log = Logger(subsystem: "app.tandemdesk", category: "audio")
    private let engine = AVAudioEngine()
    private let buffer: JitterBuffer
    private var source: AVAudioSourceNode?
    private var rate = 48_000.0
    private var retry: DispatchWorkItem?
    private(set) var failure: String?
    var isPaused = false {
        didSet {
            if isPaused != oldValue { start() }
        }
    }

    init(buffer: JitterBuffer) {
        self.buffer = buffer
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            self?.start()
        }
    }

    var outputRate: Double {
        engine.outputNode.outputFormat(forBus: 0).sampleRate
    }

    func configure(rate newRate: Double) {
        if newRate == rate && (engine.isRunning || isPaused) { return }
        rate = newRate
        start()
    }

    func start() {
        retry?.cancel()
        engine.stop()
        if isPaused { return }
        if let source { engine.detach(source) }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else { return }
        let node = AVAudioSourceNode(format: format) { [buffer] _, _, count, list in
            let outputs = UnsafeMutableAudioBufferListPointer(list)
            guard outputs.count == 2,
                  let left = outputs[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = outputs[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            buffer.render(frames: Int(count), left: left, right: right)
            return noErr
        }
        source = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        do {
            try engine.start()
            failure = nil
        } catch {
            Self.log.error("audio engine failed: \(error.localizedDescription)")
            failure = error.localizedDescription
            let next = DispatchWorkItem { [weak self] in self?.start() }
            retry = next
            DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: next)
        }
    }
}
