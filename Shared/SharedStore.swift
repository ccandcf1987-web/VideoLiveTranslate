import Foundation

enum SharedStore {
    static let appGroup = "group.com.king.videolivetranslate"
    static let notificationName = "com.king.videolivetranslate.newText"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: appGroup) ?? .standard
    }

    static var recognizedText: String {
        get { defaults.string(forKey: "recognizedText") ?? "" }
        set {
            defaults.set(newValue, forKey: "recognizedText")
            defaults.set(Date().timeIntervalSince1970, forKey: "recognizedAt")
            postNotification()
        }
    }

    static var speechLocale: String {
        get { defaults.string(forKey: "speechLocale") ?? "en-US" }
        set { defaults.set(newValue, forKey: "speechLocale") }
    }

    static var isBroadcasting: Bool {
        get { defaults.bool(forKey: "isBroadcasting") }
        set {
            defaults.set(newValue, forKey: "isBroadcasting")
            postNotification()
        }
    }

    static func postNotification() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(notificationName as CFString),
            nil, nil, true
        )
    }
}
