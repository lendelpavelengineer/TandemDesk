import AppKit

// Status menu state
struct StatusMenuState {
    var symbol: String
    var isEnabled: Bool
    var control: String
    var pairingCode: String
    var needsPermission: Bool
    var canSwitch: Bool
    var isRemote: Bool
    var commandActsAsControl: Bool
    var controllers: [String]
    var sharesControllers: Bool
    var audio: String
    var audioDetails: [String]
    var addresses: [String]
    var bufferMilliseconds: Int?
    var pointerSpeedPercent: Int
}

// Status menu actions
struct StatusMenuActions {
    var toggleEnabled: () -> Void
    var toggleRemote: () -> Void
    var requestPermission: () -> Void
    var copyCode: () -> Void
    var replaceCode: () -> Void
    var toggleCommandKey: () -> Void
    var toggleControllers: () -> Void
    var selectPointerSpeed: (Int) -> Void
    var selectBuffer: (Int?) -> Void
}

// Status menu
final class StatusMenu {
    private static let speeds = [50, 75, 100, 150, 200, 300]
    private static let buffers: [Int?] = [nil, 20, 40, 80, 150, 300]

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let control = ActionItem.label()
    private let enabled = ActionItem("TandemDesk on (hold right ⌘)")
    private let toggle = ActionItem("Control the PC (double-tap right ⌘)")
    private let permission = ActionItem("Allow keyboard and trackpad control…")
    private let code = ActionItem("")
    private let replace = ActionItem("New pairing code")
    private let command = ActionItem("⌘ works as Ctrl")
    private let share = ActionItem("Share controllers with the PC as one")
    private let controllers = ActionItem.label()
    private let audio = ActionItem.label()
    private let audioDetails = [ActionItem.label(), ActionItem.label(), ActionItem.label()]
    private let address = ActionItem.label()
    private var speedItems: [(Int, ActionItem)] = []
    private var bufferItems: [(Int?, ActionItem)] = []

    init(actions: StatusMenuActions) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        enabled.handler = actions.toggleEnabled
        toggle.handler = actions.toggleRemote
        permission.handler = actions.requestPermission
        code.handler = actions.copyCode
        replace.handler = actions.replaceCode
        command.handler = actions.toggleCommandKey
        share.handler = actions.toggleControllers
        speedItems = Self.speeds.map { percent in
            (percent, ActionItem("\(percent)%") { actions.selectPointerSpeed(percent) })
        }
        bufferItems = Self.buffers.map { size in
            (size, ActionItem(size.map { "\($0) ms" } ?? "Automatic") { actions.selectBuffer(size) })
        }
        [enabled, control, toggle, permission, code, replace, command].forEach(menu.addItem)
        menu.addItem(Self.submenu("Pointer speed", speedItems.map(\.1)))
        menu.addItem(.separator())
        [share, controllers].forEach(menu.addItem)
        menu.addItem(.separator())
        ([audio] + audioDetails).forEach(menu.addItem)
        menu.addItem(Self.submenu("Audio buffer", bufferItems.map(\.1)))
        menu.addItem(.separator())
        menu.addItem(address)
        menu.addItem(NSMenuItem(title: "Quit TandemDesk", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
    }

    func render(_ state: StatusMenuState) {
        item.button?.image = NSImage(systemSymbolName: state.symbol, accessibilityDescription: "TandemDesk")
        enabled.state = state.isEnabled ? .on : .off
        control.title = state.control
        toggle.isEnabled = state.canSwitch
        toggle.state = state.isRemote ? .on : .off
        permission.isHidden = !state.needsPermission
        code.title = "Pairing code: \(state.pairingCode)  (click to copy)"
        command.state = state.commandActsAsControl ? .on : .off
        share.state = state.sharesControllers ? .on : .off
        controllers.title = state.controllers.isEmpty
            ? "No controllers connected to the Mac" : "Controllers: " + state.controllers.joined(separator: ", ")
        audio.title = state.audio
        for (index, line) in audioDetails.enumerated() {
            line.isHidden = index >= state.audioDetails.count
            if !line.isHidden { line.title = state.audioDetails[index] }
        }
        address.title = "Mac address: " + state.addresses.joined(separator: ", ")
        speedItems.forEach { $0.1.state = $0.0 == state.pointerSpeedPercent ? .on : .off }
        bufferItems.forEach { $0.1.state = $0.0 == state.bufferMilliseconds ? .on : .off }
    }

    private static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let menu = NSMenu()
        menu.autoenablesItems = false
        items.forEach(menu.addItem)
        let root = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        root.submenu = menu
        return root
    }
}

// Action item
final class ActionItem: NSMenuItem {
    var handler: () -> Void = {}

    init(_ title: String, handler: @escaping () -> Void = {}) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("ActionItem is created in code")
    }

    static func label() -> ActionItem {
        let item = ActionItem("")
        item.isEnabled = false
        return item
    }

    @objc private func run() {
        handler()
    }
}
