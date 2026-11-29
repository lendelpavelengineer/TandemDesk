import AppKit

// Overlay
final class Overlay {
    private static let duration = 1.4
    private static let padding = NSSize(width: 32, height: 18)
    private var panel: NSPanel?

    func show(_ text: String, isOn: Bool) {
        panel?.orderOut(nil)
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 34, weight: .semibold)
        label.textColor = .white
        label.sizeToFit()
        label.setFrameOrigin(NSPoint(x: Self.padding.width, y: Self.padding.height))

        let size = NSSize(width: label.frame.width + Self.padding.width * 2, height: label.frame.height + Self.padding.height * 2)
        let background = NSView(frame: NSRect(origin: .zero, size: size))
        background.wantsLayer = true
        let color = isOn ? NSColor.systemGreen.blended(withFraction: 0.45, of: .black) : NSColor.black
        background.layer?.backgroundColor = color?.withAlphaComponent(0.88).cgColor
        background.layer?.cornerRadius = 16
        background.addSubview(label)

        let screen = NSScreen.main?.frame ?? .zero
        let origin = NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2)
        let window = NSPanel(contentRect: NSRect(origin: origin, size: size),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.level = .screenSaver
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.contentView = background
        window.orderFrontRegardless()
        panel = window

        DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration) { [weak self, weak window] in
            guard let window, self?.panel === window else { return }
            window.orderOut(nil)
        }
    }
}
