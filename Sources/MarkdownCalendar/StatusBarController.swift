import AppKit
import Combine
import SwiftUI

/// Manages the menu-bar status item showing today's entries.
/// Subscribes to EntryStore and rebuilds the menu whenever entries change.
@MainActor
final class StatusBarController: NSObject {
    private var statusItem: NSStatusItem!
    private var cancellables: Set<AnyCancellable> = []
    private weak var store: EntryStore?

    init(store: EntryStore) {
        super.init()
        self.store = store
        setupItem()
        rebuild()
        store.$entries
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                Task { @MainActor in
                    self?.rebuild()
                }
            }
            .store(in: &cancellables)
        // Re-render daily at midnight
        scheduleMidnightRefresh()
    }

    private func setupItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let img = NSImage(systemSymbolName: "calendar", accessibilityDescription: "Markdown Calendar")
            img?.isTemplate = true
            button.image = img
            button.imagePosition = .imageLeft
        }
    }

    private func rebuild() {
        guard let store else { return }
        let menu = NSMenu()

        let todayLabel = todayString()
        let header = NSMenuItem(title: todayLabel, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(NSMenuItem.separator())

        let todays = store.entries(on: Date())
        if todays.isEmpty {
            let none = NSMenuItem(title: "No entries today", action: nil, keyEquivalent: "")
            none.isEnabled = false
            menu.addItem(none)
        } else {
            for entry in todays.prefix(12) {
                let prefix: String = entry.hasTime
                    ? "  \(DateUtil.formatTime(entry.date))   "
                    : "    ·    "
                let item = NSMenuItem(
                    title: "\(prefix)\(entry.title)",
                    action: #selector(openEntry(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = entry.id
                menu.addItem(item)
            }
            if todays.count > 12 {
                let more = NSMenuItem(title: "… and \(todays.count - 12) more", action: nil, keyEquivalent: "")
                more.isEnabled = false
                menu.addItem(more)
            }
        }
        menu.addItem(NSMenuItem.separator())
        let openApp = NSMenuItem(title: "Open Markdown Calendar", action: #selector(openApp), keyEquivalent: "")
        openApp.target = self
        menu.addItem(openApp)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        statusItem.menu = menu

        // Show count badge in title
        if let button = statusItem.button {
            let count = todays.count
            button.title = count > 0 ? " \(count)" : ""
        }
    }

    private func todayString() -> String {
        let f = DateFormatter()
        f.dateFormat = "EEEE, MMMM d"
        return f.string(from: Date())
    }

    @objc private func openApp() {
        if let store {
            store.selectedDate = DateUtil.startOfDay(Date())
            store.displayedMonth = Date()
        }
        NSApp.activate(ignoringOtherApps: true)
        for window in NSApp.windows where window.canBecomeMain {
            window.makeKeyAndOrderFront(nil)
        }
    }

    @objc private func openEntry(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String,
              let store,
              let entry = store.entries.first(where: { $0.id == id }) else { return }
        store.selectedDate = DateUtil.startOfDay(entry.date)
        store.displayedMonth = entry.date
        NSApp.activate(ignoringOtherApps: true)
        for window in NSApp.windows where window.canBecomeMain {
            window.makeKeyAndOrderFront(nil)
        }
        // Notify the app to open this entry. We post a Notification so SwiftUI can pick it up.
        NotificationCenter.default.post(name: .openEntry, object: entry.id)
    }

    private func scheduleMidnightRefresh() {
        let cal = Calendar.current
        let now = Date()
        guard let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))?.addingTimeInterval(5) else { return }
        let interval = tomorrow.timeIntervalSince(now)
        DispatchQueue.main.asyncAfter(deadline: .now() + interval) { [weak self] in
            Task { @MainActor in
                self?.rebuild()
                self?.scheduleMidnightRefresh()
            }
        }
    }
}

extension Notification.Name {
    static let openEntry = Notification.Name("MdCal.openEntry")
}
