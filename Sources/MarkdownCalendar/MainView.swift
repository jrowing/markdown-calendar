import SwiftUI

struct MainView: View {
    @EnvironmentObject var store: EntryStore
    let onEdit: (Entry) -> Void
    let onCreate: (Date) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Toolbar(onCreate: onCreate)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color(NSColor.windowBackgroundColor))
            Divider()
            HStack(spacing: 0) {
                if store.showRequirementsPanel {
                    RequirementsPanel(onEdit: onEdit)
                        .frame(width: 340)
                    Divider()
                }
                Group {
                    switch store.view {
                    case .month:
                        MonthView(onEdit: onEdit, onCreate: onCreate)
                    case .week:
                        WeekView(onEdit: onEdit, onCreate: onCreate)
                    case .timeline:
                        TimelineView(onEdit: onEdit)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                DetailPanel(onEdit: onEdit, onCreate: onCreate)
                    .frame(width: 360)
            }
        }
    }
}

struct Toolbar: View {
    @EnvironmentObject var store: EntryStore
    let onCreate: (Date) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Picker("View", selection: $store.view) {
                Text("Calendar").tag(EntryStore.ViewMode.month)
                Text("Week").tag(EntryStore.ViewMode.week)
                Text("Timeline").tag(EntryStore.ViewMode.timeline)
            }
            .pickerStyle(.segmented)
            .fixedSize()

            // Tag filter
            Menu(store.filterTag ?? "All entries") {
                Button("All entries") { store.filterTag = nil }
                Divider()
                ForEach(store.allTagsWithCounts, id: \.0) { tag, count in
                    Button("\(tag) (\(count))") { store.filterTag = tag }
                }
            }
            .frame(maxWidth: 160)

            // Requirements toggle
            Toggle(isOn: $store.showRequirementsPanel) {
                Label("Requirements", systemImage: "checklist")
            }
            .toggleStyle(.button)
            .controlSize(.regular)

            Spacer()

            if let folder = store.folderURL {
                Text(folder.lastPathComponent)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Button {
                onCreate(store.selectedDate)
            } label: {
                Label("New entry", systemImage: "plus")
            }
            .keyboardShortcut("n", modifiers: .command)

            Button { store.reload() } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help("Refresh")

            Button { store.pickFolder() } label: {
                Image(systemName: "folder")
            }
            .help("Change folder")
        }
    }
}
