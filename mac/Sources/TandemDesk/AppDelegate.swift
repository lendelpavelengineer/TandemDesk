import AppKit
import TandemCore

// App delegate
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings()
    private let buffer = JitterBuffer()
    private let overlay = Overlay()
    private let cursor = CursorLock()
    private let gamepads = GamepadMonitor()
    private var forwarder = PadForwarder()
    private lazy var player = AudioPlayer(buffer: buffer)
    private lazy var server = ControlServer(code: settings.pairingCode)
    private lazy var receiver = AudioReceiver(buffer: buffer, name: Host.current().localizedName ?? "Mac") { [weak self] rate in
        DispatchQueue.main.async { self?.player.configure(rate: rate) }
    }
    private lazy var router = InputRouter(send: { [weak self] in self?.server.send($0) },
                                          isAvailable: { [weak self] in self?.server.peer != nil })
    private lazy var tap = EventTap(router: router)
    private var menu: StatusMenu?
    private var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
                                                         reason: "Streaming audio")
        configureRouter()
        observeSystemEvents()
        buffer.setTarget(milliseconds: settings.bufferMilliseconds.map(Double.init))
        menu = StatusMenu(actions: actions)
        player.start()
        startGamepads()
        do {
            try receiver.start()
            try server.start()
        } catch {
            fail(error)
        }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        tick()
    }

    func applicationWillTerminate(_ notification: Notification) {
        router.setRemote(false)
    }

    private func configureRouter() {
        router.keyMap = KeyMap(commandActsAsControl: settings.commandActsAsControl)
        router.pointerSpeed = Double(settings.pointerSpeedPercent) / 100
        router.onModeChange = { [weak self] isRemote in
            self?.cursor.set(isRemote)
            self?.overlay.show(isRemote ? "PC control ON" : "PC control OFF", isOn: isRemote)
            DispatchQueue.main.async { self?.refresh() }
        }
        router.onUnavailable = { [weak self] in self?.overlay.show("PC is not connected", isOn: false) }
        router.onEnabledChange = { [weak self] isEnabled in
            self?.overlay.show(isEnabled ? "TandemDesk ON" : "TandemDesk OFF", isOn: isEnabled)
            DispatchQueue.main.async {
                self?.player.isPaused = !isEnabled
                self?.refresh()
            }
        }
        server.onSessionChange = { [weak self] _ in
            DispatchQueue.main.async {
                self?.router.setRemote(false)
                self?.forwarder.reset()
                self?.refresh()
            }
        }
    }

    private func observeSystemEvents() {
        let leave: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.router.setRemote(false) }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main, using: leave)
        }
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsLocked"),
                                                            object: nil, queue: .main, using: leave)
    }

    private func startGamepads() {
        gamepads.onPoll = { [weak self] pads in
            guard let self else { return }
            let isActive = router.isEnabled && settings.sharesControllers && server.peer != nil
            forwarder.update(pads: pads, isActive: isActive, time: ProcessInfo.processInfo.systemUptime)
                .forEach(server.send)
        }
        gamepads.start()
    }

    private var actions: StatusMenuActions {
        StatusMenuActions(
            toggleEnabled: { [weak self] in
                guard let self else { return }
                router.setEnabled(!router.isEnabled)
            },
            toggleRemote: { [weak self] in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.router.setRemote(!self.router.isRemote)
                }
            },
            requestPermission: { [weak self] in self?.requestPermission() },
            copyCode: { [weak self] in self?.copyCode() },
            replaceCode: { [weak self] in self?.replaceCode() },
            toggleCommandKey: { [weak self] in
                guard let self else { return }
                router.setRemote(false)
                settings.commandActsAsControl.toggle()
                router.keyMap.commandActsAsControl = settings.commandActsAsControl
                refresh()
            },
            toggleControllers: { [weak self] in
                self?.settings.sharesControllers.toggle()
                self?.refresh()
            },
            selectPointerSpeed: { [weak self] percent in
                self?.settings.pointerSpeedPercent = percent
                self?.router.pointerSpeed = Double(percent) / 100
                self?.refresh()
            },
            selectBuffer: { [weak self] size in
                self?.settings.bufferMilliseconds = size
                self?.buffer.setTarget(milliseconds: size.map(Double.init))
                self?.refresh()
            })
    }

    private func requestPermission() {
        let prompt = "AXTrustedCheckOptionPrompt"
        guard !AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary),
              let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    private func copyCode() {
        let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(settings.pairingCode.formatted, forType: .string)
        NSPasteboard.general.setString("", forType: concealed)
        overlay.show("Code copied", isOn: true)
    }

    private func replaceCode() {
        let code = PairingCode.random()
        settings.pairingCode = code
        router.setRemote(false)
        server.replaceCode(code)
        refresh()
    }

    private func tick() {
        tap.followPermission()
        refresh()
    }

    private func refresh() {
        let status = receiver.status
        let peer = server.peer
        menu?.render(StatusMenuState(
            symbol: symbol(isReceiving: status.sender != nil),
            isEnabled: router.isEnabled,
            control: controlDescription(peer: peer),
            pairingCode: settings.pairingCode.formatted,
            needsPermission: !tap.isRunning,
            canSwitch: router.isEnabled && tap.isRunning && peer != nil,
            isRemote: router.isRemote,
            commandActsAsControl: settings.commandActsAsControl,
            controllers: gamepads.names,
            sharesControllers: settings.sharesControllers,
            audio: player.failure.map { "Audio output failed: \($0)" }
                ?? status.sender.map { "Playing audio from \($0)" } ?? "Waiting for audio",
            audioDetails: status.sender == nil ? [] : audioDetails(status),
            addresses: NetworkInterfaces.localAddresses(),
            bufferMilliseconds: settings.bufferMilliseconds,
            pointerSpeedPercent: settings.pointerSpeedPercent))
    }

    private func symbol(isReceiving: Bool) -> String {
        if !router.isEnabled { return "speaker.slash" }
        if router.isRemote { return "keyboard.fill" }
        return isReceiving ? "speaker.wave.2.fill" : "speaker"
    }

    private func controlDescription(peer: String?) -> String {
        if !router.isEnabled { return "TandemDesk is off" }
        if !tap.isRunning { return "Control: permission needed" }
        if let peer { return router.isRemote ? "Controlling the PC (\(peer))" : "PC ready (\(peer))" }
        return server.recentlyRejected ? "Control: rejected a wrong pairing code" : "Control: PC not connected"
    }

    private func audioDetails(_ status: ReceiverStatus) -> [String] {
        let statistics = buffer.statistics
        let output = player.outputRate
        let path = output != Double(status.rate) ? String(format: "Mac output is %.0f Hz", output)
            : statistics.isCorrecting ? "correcting clock drift" : "unmodified samples"
        return [
            "\(status.rate) Hz, 32-bit float, \(path)",
            String(format: "Buffer %.0f ms of %.0f ms", statistics.fillMilliseconds, statistics.targetMilliseconds),
            "Recovered \(status.recovered), lost \(status.lost), dropouts \(statistics.dropouts)",
        ]
    }

    private func fail(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "TandemDesk cannot start"
        alert.informativeText = error.localizedDescription
        alert.runModal()
        NSApplication.shared.terminate(nil)
    }
}
