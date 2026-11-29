import CoreGraphics
import Darwin
import Foundation

// Cursor lock
final class CursorLock {
    private var isLocked = false

    func set(_ locked: Bool) {
        guard locked != isLocked else { return }
        isLocked = locked
        allowBackgroundCursorChanges()
        CGAssociateMouseAndMouseCursorPosition(locked ? 0 : 1)
        if locked {
            CGDisplayHideCursor(CGMainDisplayID())
        } else {
            CGDisplayShowCursor(CGMainDisplayID())
        }
    }

    private func allowBackgroundCursorChanges() {
        typealias DefaultConnection = @convention(c) () -> Int32
        typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        let everyImage = UnsafeMutableRawPointer(bitPattern: -2)
        guard let connectionSymbol = dlsym(everyImage, "_CGSDefaultConnection"),
              let propertySymbol = dlsym(everyImage, "CGSSetConnectionProperty") else { return }
        let connection = unsafeBitCast(connectionSymbol, to: DefaultConnection.self)()
        let setProperty = unsafeBitCast(propertySymbol, to: SetProperty.self)
        _ = setProperty(connection, connection, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }
}
