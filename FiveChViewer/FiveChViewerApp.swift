import SwiftUI

@main
struct FiveChViewerApp: App {
    @StateObject private var store = UserDataStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
