import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        MainThreadHangMonitor.shared.start()
    }
}

@main
struct GitHubDiffViewerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = PullRequestStore(client: GitHubCLIClient())

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                .frame(minWidth: 1180, minHeight: 760)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unifiedCompact)
        .commands {
            SidebarCommands()

            CommandGroup(after: .newItem) {
                Button("Refresh Pull Requests") {
                    Task { await store.refreshPullRequests() }
                }
                .keyboardShortcut("r", modifiers: [.command])
                .disabled(!store.canRefresh)
            }
        }

        Settings {
            SettingsView(store: store)
        }
    }
}
