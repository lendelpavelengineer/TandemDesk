import Foundation
import TandemCore

// Settings
struct Settings {
    private enum Key {
        static let pairingCode = "pairingCode"
        static let bufferMilliseconds = "bufferMilliseconds"
        static let commandActsAsControl = "commandActsAsControl"
        static let pointerSpeedPercent = "pointerSpeedPercent"
        static let sharesControllers = "sharesControllers"
    }

    private let store = UserDefaults.standard

    var pairingCode: PairingCode {
        get {
            if let saved = store.string(forKey: Key.pairingCode).flatMap(PairingCode.init) { return saved }
            let created = PairingCode.random()
            store.set(created.value, forKey: Key.pairingCode)
            return created
        }
        nonmutating set { store.set(newValue.value, forKey: Key.pairingCode) }
    }

    var bufferMilliseconds: Int? {
        get { (store.object(forKey: Key.bufferMilliseconds) as? Int).flatMap { $0 > 0 ? $0 : nil } }
        nonmutating set { store.set(newValue ?? 0, forKey: Key.bufferMilliseconds) }
    }

    var commandActsAsControl: Bool {
        get { store.object(forKey: Key.commandActsAsControl) as? Bool ?? true }
        nonmutating set { store.set(newValue, forKey: Key.commandActsAsControl) }
    }

    var sharesControllers: Bool {
        get { store.object(forKey: Key.sharesControllers) as? Bool ?? true }
        nonmutating set { store.set(newValue, forKey: Key.sharesControllers) }
    }

    var pointerSpeedPercent: Int {
        get { store.object(forKey: Key.pointerSpeedPercent) as? Int ?? 100 }
        nonmutating set { store.set(newValue, forKey: Key.pointerSpeedPercent) }
    }
}
