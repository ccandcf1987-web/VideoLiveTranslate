import SwiftUI

@main
struct VideoLiveTranslateApp: App {
    @StateObject private var model = SubtitleModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
        }
    }
}
