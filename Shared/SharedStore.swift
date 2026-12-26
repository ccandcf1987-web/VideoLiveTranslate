import Foundation
import Security

enum SharedStore {
    /// Fallback only. SideStore/AltStore re-sign with the user's personal
    /// team and provision their own App Group name, so the group baked into
    /// the unsigned IPA usually does NOT match the signed app. Read the
    /// group this process was actually signed with; main app and broadcast
    /// extension receive the same provisioned group when the extension is
    /// kept during SideStore installation.
    static let appGroup: String = {
        // Parse embedded.mobileprovision for provisioned app group.
        if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: url),
           let text = String(data: data, encoding: .isoLatin1),
           let range = text.range(of: "com.apple.security.application-groups"),
           let start = text.range(of: "<string>", range: range.upperBound..<text.endIndex),
           let end = text.range(of: "</string>", range: start.upperBound..<text.endIndex) {
            let group = String(text[start.upperBound..<end.lowerBound])
            if !group.isEmpty { return group }
        }
        return "group.com.king.videolivetranslate"
    }()

    /// True when iOS actually gave this process the shared container.
    /// Shown in the UI so a screenshot immediately tells whether the
    /// extension -> main app channel can work at all.
    static var hasSharedContainer: Bool {
        FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroup
        ) != nil
    }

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
