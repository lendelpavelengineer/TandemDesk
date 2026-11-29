import ApplicationServices
import TandemCore

// Event tap
final class EventTap {
    private static let types: [CGEventType] = [
        .keyDown, .keyUp, .flagsChanged, .mouseMoved, .scrollWheel,
        .leftMouseDown, .leftMouseUp, .leftMouseDragged,
        .rightMouseDown, .rightMouseUp, .rightMouseDragged,
        .otherMouseDown, .otherMouseUp, .otherMouseDragged,
    ]

    private let router: InputRouter
    private var port: CFMachPort?

    init(router: InputRouter) {
        self.router = router
    }

    var isRunning: Bool { port != nil }

    func followPermission() {
        if !AXIsProcessTrusted() {
            stop()
        } else if port == nil {
            start()
        }
    }

    private func start() {
        let mask = Self.types.reduce(CGEventMask(0)) { $0 | CGEventMask(1) << $1.rawValue }
        let callback: CGEventTapCallBack = { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let tap = Unmanaged<EventTap>.fromOpaque(context).takeUnretainedValue()
            return tap.consumes(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        guard let created = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                              eventsOfInterest: mask, callback: callback,
                                              userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        port = created
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, created, 0), .commonModes)
        CGEvent.tapEnable(tap: created, enable: true)
    }

    private func stop() {
        guard let port else { return }
        router.setRemote(false)
        CFMachPortInvalidate(port)
        self.port = nil
    }

    private func consumes(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            router.setRemote(false)
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return false
        }
        guard let input = InputEvent(type, event) else { return false }
        return router.handle(input, time: ProcessInfo.processInfo.systemUptime)
    }
}
