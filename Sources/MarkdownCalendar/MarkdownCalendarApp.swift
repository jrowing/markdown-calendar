import SwiftUI
import AppKit

@main
struct MarkdownCalendarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup("Markdown Calendar") {
            ContentView()
                .environmentObject(appDelegate.store)
                .environmentObject(appDelegate)
                .frame(minWidth: 1100, minHeight: 700)
                .onReceive(NotificationCenter.default.publisher(for: .openEntry)) { note in
                    if let id = note.object as? String,
                       let entry = appDelegate.store.entries.first(where: { $0.id == id }) {
                        appDelegate.entryToOpen = entry
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands {
            // File menu
            CommandGroup(replacing: .newItem) {
                Button("New Entry…") {
                    appDelegate.requestNewEntry()
                }
                .keyboardShortcut("n", modifiers: .command)
            }
            CommandGroup(after: .newItem) {
                Button("Open Folder…") {
                    appDelegate.store.pickFolder()
                }
                .keyboardShortcut("o", modifiers: .command)
                Divider()
                Button("Reload") {
                    appDelegate.store.reload()
                }
                .keyboardShortcut("r", modifiers: .command)
                Button("Disconnect Folder") {
                    appDelegate.store.disconnect()
                }
            }
            // Navigate menu
            CommandMenu("Navigate") {
                Button("Today") {
                    appDelegate.store.selectedDate = DateUtil.startOfDay(Date())
                    appDelegate.store.displayedMonth = Date()
                    appDelegate.store.weekAnchor = Date()
                    appDelegate.store.requirementsWeekAnchor = Date()
                }
                .keyboardShortcut("t", modifiers: .command)
                Divider()
                Button("Month View") {
                    appDelegate.store.view = .month
                }
                .keyboardShortcut("1", modifiers: .command)
                Button("Week View") {
                    appDelegate.store.view = .week
                }
                .keyboardShortcut("2", modifiers: .command)
                Button("Timeline View") {
                    appDelegate.store.view = .timeline
                }
                .keyboardShortcut("3", modifiers: .command)
                Divider()
                Button("Toggle Requirements Panel") {
                    appDelegate.store.showRequirementsPanel.toggle()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            }
        }
    }
}

/// AppDelegate hosts the long-lived store + status-bar controller.
/// SwiftUI's `App` body is recreated frequently, so anything that needs to outlive
/// view rebuilds (the tray, the store, file watching) lives here.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    let store = EntryStore()
    var statusBar: StatusBarController?

    /// Entry the user clicked from the tray menu — read & cleared by ContentView.
    @Published var entryToOpen: Entry? = nil

    /// Set to true to ask MainView to open the create-entry sheet for the
    /// currently-selected date (driven by the File → New Entry menu).
    @Published var newEntryRequested: Bool = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        // SPM-built executables don't get a default activation policy.
        // Setting .regular makes the app behave like a normal Mac app:
        // shows up in the dock, has a menu bar, can be foregrounded.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        statusBar = StatusBarController(store: store)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Keep the app alive in the menu bar even when the window is closed.
        return false
    }

    func requestNewEntry() {
        // Bring window to the front, then signal MainView to open the editor sheet.
        NSApp.activate(ignoringOtherApps: true)
        for window in NSApp.windows where window.canBecomeMain {
            window.makeKeyAndOrderFront(nil)
        }
        newEntryRequested = true
    }
}
