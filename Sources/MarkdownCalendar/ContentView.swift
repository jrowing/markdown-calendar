import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: EntryStore
    @EnvironmentObject var appDelegate: AppDelegate
    @State private var editingEntry: Entry? = nil
    @State private var creatingForDate: Date? = nil

    var body: some View {
        Group {
            if store.folderURL == nil {
                WelcomeView()
            } else {
                MainView(
                    onEdit: { editingEntry = $0 },
                    onCreate: { creatingForDate = $0 }
                )
            }
        }
        .frame(minWidth: 1100, minHeight: 700)
        .sheet(item: $editingEntry) { entry in
            EntryEditor(mode: .edit(entry)) { editingEntry = nil }
                .environmentObject(store)
        }
        .sheet(isPresented: Binding(
            get: { creatingForDate != nil },
            set: { if !$0 { creatingForDate = nil } }
        )) {
            if let date = creatingForDate {
                EntryEditor(mode: .create(date)) { creatingForDate = nil }
                    .environmentObject(store)
            }
        }
        .alert("Error",
               isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
               ),
               actions: { Button("OK", role: .cancel) {} },
               message: { Text(store.errorMessage ?? "") }
        )
        // Tray clicked an entry — open it for editing
        .onChange(of: appDelegate.entryToOpen) { newValue in
            if let entry = newValue {
                editingEntry = entry
                appDelegate.entryToOpen = nil
            }
        }
        // File → New Entry pressed
        .onChange(of: appDelegate.newEntryRequested) { newValue in
            if newValue {
                creatingForDate = store.selectedDate
                appDelegate.newEntryRequested = false
            }
        }
    }
}

struct WelcomeView: View {
    @EnvironmentObject var store: EntryStore

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "calendar")
                .font(.system(size: 56))
                .foregroundStyle(.tertiary)
            Text("Markdown Calendar")
                .font(.title)
                .fontWeight(.semibold)
            Text("Pick a folder of markdown files. Each file's `date:` front-matter field decides where it shows up on the calendar.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 400)

            Button("Choose folder…") {
                store.pickFolder()
            }
            .controlSize(.large)
            .keyboardShortcut("o", modifiers: .command)
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 4) {
                Text("Example file:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("""
                ---
                title: Project kickoff
                date: 2026-05-12 14:30
                tags: [work, meeting]
                ---

                Notes from today's kickoff…

                ## Requirements

                - projector
                - handouts
                """)
                .font(.system(.caption, design: .monospaced))
                .padding(12)
                .background(Color(NSColor.controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            .padding(.top, 24)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
