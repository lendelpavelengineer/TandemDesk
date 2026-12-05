import Foundation
import TandemCore

// Test signal
func signal(_ frame: Int) -> Float {
    let hash = UInt32(truncatingIfNeeded: frame) &* 2_654_435_761
    return Float(hash & 0xFFFFFF) / 16_777_216 - 0.5
}

func report(_ text: String) {
    print(text)
    fflush(stdout)
}

// Audio probe
func probeAudio(port: UInt16, seconds: Double, rate: Int) throws {
    let buffer = JitterBuffer()
    let receiver = AudioReceiver(buffer: buffer, name: "Probe") { _ in }
    try receiver.start(port: port)
    report("ready")
    while receiver.status.received == 0 { usleep(1_000) }
    let blockSize = 512
    var left = [Float](repeating: 0, count: blockSize)
    var right = [Float](repeating: 0, count: blockSize)
    var output: [Float] = []
    var next = Date()
    let end = next.addingTimeInterval(seconds + 2)
    while Date() < end {
        left.withUnsafeMutableBufferPointer { leftPointer in
            right.withUnsafeMutableBufferPointer { rightPointer in
                guard let leftBase = leftPointer.baseAddress, let rightBase = rightPointer.baseAddress else { return }
                buffer.render(frames: blockSize, left: leftBase, right: rightBase)
            }
        }
        output += left
        next = next.addingTimeInterval(Double(blockSize) / Double(rate))
        Thread.sleep(until: next)
    }
    let total = Int(seconds * Double(rate))
    var positions: [UInt32: Int] = [:]
    for frame in 0..<total { positions[signal(frame).bitPattern] = frame }
    var identical = Set<Int>()
    for index in output.indices.dropLast() {
        guard let frame = positions[output[index].bitPattern], output[index + 1] == signal(frame + 1) else { continue }
        identical.formUnion([frame, frame + 1])
    }
    let status = receiver.status
    let statistics = buffer.statistics
    let share = 100 * Double(identical.count) / Double(total)
    report("result identical=\(String(format: "%.3f", share)) recovered=\(status.recovered) lost=\(status.lost) "
        + "dropouts=\(statistics.dropouts) skips=\(statistics.skips)")
}

// Control probe
func probeControl(port: UInt16, code: PairingCode) throws {
    let server = ControlServer(code: code)
    nonisolated(unsafe) let router = InputRouter(send: { server.send($0) }, isAvailable: { server.peer != nil })
    server.onSessionChange = { peer in
        DispatchQueue.main.async {
            router.setRemote(false)
            report("peer \(peer == nil ? "lost" : "connected") remote=\(router.isRemote)")
        }
    }
    try server.start(port: port)
    report("ready")
    var clock = 100.0
    func feed(_ event: InputEvent, after delay: Double = 0.05) {
        clock += delay
        _ = router.handle(event, time: clock)
    }
    var forwarder = PadForwarder()
    func share(_ pads: [PadState], isActive: Bool = true) {
        clock += 0.2
        forwarder.update(pads: pads, isActive: isActive, time: clock).forEach(server.send)
    }
    func doubleTap() {
        clock += 1
        for _ in 0..<2 {
            feed(.modifier(MacKey.rightCommand, flags: 0x100010))
            feed(.modifier(MacKey.rightCommand, flags: 0))
        }
    }
    Thread {
        while let command = readLine() {
            DispatchQueue.main.sync {
                switch command {
                case "script":
                    doubleTap()
                    feed(.move(x: 12, y: -7))
                    feed(.button(0, isDown: true))
                    feed(.move(x: 3, y: 4))
                    feed(.button(0, isDown: false))
                    feed(.scroll(vertical: 30, horizontal: -12))
                    feed(.key(0, isDown: true, isCommandHeld: false))
                    feed(.key(0, isDown: false, isCommandHeld: false))
                    feed(.modifier(MacKey.leftCommand, flags: 0x100008))
                    feed(.key(8, isDown: true, isCommandHeld: true))
                    feed(.key(8, isDown: false, isCommandHeld: true))
                    feed(.modifier(MacKey.leftCommand, flags: 0))
                    feed(.key(123, isDown: true, isCommandHeld: false))
                    feed(.key(123, isDown: false, isCommandHeld: false))
                    doubleTap()
                case "hold":
                    doubleTap()
                    feed(.modifier(MacKey.leftShift, flags: 0x20002))
                    feed(.key(13, isDown: true, isCommandHeld: false))
                    feed(.button(1, isDown: true))
                case "pads":
                    share([PadState(buttons: .a, leftStick: SIMD2(0, 1)), PadState(rightStick: SIMD2(-1, 0))])
                case "unplug":
                    share([])
                case "status":
                    report("status connected=\(server.peer != nil) rejected=\(server.recentlyRejected)")
                default:
                    break
                }
            }
        }
        exit(0)
    }.start()
    RunLoop.main.run()
}

// Entry
let arguments = Array(CommandLine.arguments.dropFirst())
do {
    if arguments.count == 4, arguments[0] == "audio", let port = UInt16(arguments[1]),
       let seconds = Double(arguments[2]), let rate = Int(arguments[3]) {
        try probeAudio(port: port, seconds: seconds, rate: rate)
    } else if arguments.count == 3, arguments[0] == "control", let port = UInt16(arguments[1]),
              let code = PairingCode(arguments[2]) {
        try probeControl(port: port, code: code)
    } else {
        report("usage: TandemProbe audio <port> <seconds> <rate> | control <port> <code>")
        exit(2)
    }
} catch {
    report(error.localizedDescription)
    exit(1)
}
