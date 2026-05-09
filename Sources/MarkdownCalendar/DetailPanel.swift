import SwiftUI

struct DetailPanel: View {
    @EnvironmentObject var store: EntryStore
    let onEdit: (Entry) -> Void
    let onCreate: (Date) -> Void

    var body: some View {
        let entries = store.entries(on: store.selectedDate)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(formattedDate)
                        .font(.title3)
                        .fontWeight(.semibold)
                    Text("\(entries.count) \(entries.count == 1 ? "entry" : "entries")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { onCreate(store.selectedDate) } label: {
                    Image(systemName: "plus")
                }
                .help("New entry on this day")
            }
            .padding(16)
            Divider()

            if entries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "doc.text")
                        .font(.system(size: 32))
                        .foregroundStyle(.tertiary)
                    Text("No entries")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(entries, id: \.id) { entry in
                            EntryCard(entry: entry, onEdit: onEdit)
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(Color(NSColor.controlBackgroundColor).opacity(0.4))
    }

    private var formattedDate: String {
        let f = DateFormatter()
        f.dateStyle = .full
        return f.string(from: store.selectedDate)
    }
}

private struct EntryCard: View {
    let entry: Entry
    let onEdit: (Entry) -> Void
    @EnvironmentObject var store: EntryStore

    var body: some View {
        Button { onEdit(entry) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.title)
                            .font(.headline)
                        Text(entry.relpath)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    Menu {
                        Button("Open in default editor") { store.openInDefaultEditor(entry) }
                        Button("Reveal in Finder") { store.revealInFinder(entry) }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }

                Text(timeDisplay)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if !entry.tags.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(entry.tags, id: \.self) { t in
                            Button {
                                store.filterTag = (store.filterTag == t) ? nil : t
                            } label: {
                                TagPill(tag: t, active: store.filterTag == t)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !entry.body.isEmpty {
                    MarkdownView(source: entry.body)
                        .padding(.top, 4)
                }

                if !entry.requirements.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Requirements")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        ForEach(entry.requirements, id: \.self) { r in
                            HStack(alignment: .top, spacing: 6) {
                                Text("•").foregroundStyle(.secondary)
                                Text(r).font(.system(size: 12))
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(NSColor.controlBackgroundColor))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color(NSColor.separatorColor), lineWidth: 0.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private var timeDisplay: String {
        guard entry.hasTime else { return "All day" }
        let s = DateUtil.formatTime(entry.date)
        if let end = entry.endDate {
            let mins = Int(end.timeIntervalSince(entry.date)) / 60
            let h = mins / 60, m = mins % 60
            var parts: [String] = []
            if h > 0 { parts.append("\(h)h") }
            if m > 0 { parts.append("\(m)m") }
            let dur = parts.joined(separator: " ")
            return "\(s) – \(DateUtil.formatTime(end)) · \(dur)"
        }
        return s
    }
}
