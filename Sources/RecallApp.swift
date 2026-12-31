import SwiftUI

@main
struct RecallApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 12) {
                Text("Recall").font(.largeTitle.bold())
                Text("build pipeline check").foregroundStyle(.secondary)
            }
        }
    }
}
