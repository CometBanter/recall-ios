import SwiftUI

@main
struct RecallApp: App {
    init() {
        RecallFont.registerAll()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
