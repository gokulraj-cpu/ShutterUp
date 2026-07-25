import Foundation
import ServiceManagement

enum LoginItemManager {

    static func register() {
        if #available(macOS 13.0, *) {
            do {
                try SMAppService.mainApp.register()
                NSLog("ShutterUp: registered as login item")
            } catch {
                NSLog("ShutterUp: login-item register failed — %@", error.localizedDescription)
            }
        }
    }

    static func unregister() {
        if #available(macOS 13.0, *) {
            do {
                try SMAppService.mainApp.unregister()
            } catch {
                NSLog("ShutterUp: login-item unregister failed — %@", error.localizedDescription)
            }
        }
    }

    static var isEnabled: Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }
}
