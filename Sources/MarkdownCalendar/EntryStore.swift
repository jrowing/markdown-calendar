import Foundation
import AppKit
import Combine

@MainActor
final class EntryStore: ObservableObject {
    @Published private(set) var entries: [Entry] = []
    @Published private(set) var folderURL: URL?
    @Published private(set) var isLoading: Bool = false
    @Published var errorMessage: String?

    // UI state
    @Published var selectedDate: Date = Calendar.current.startOfDay(for: Date())
    @Published var displayedMonth: Date = Date()
    @Published var weekAnchor: Date = Date()
    @Published var view: ViewMode = .month
    @Published var filterTag: String? = nil
    @Published var showRequirementsPanel: Bool = false
    @Published var requirementsMode: RequirementsMode = .aggregated
    @Published var requirementsWeekAnchor: Date = Date()

    enum ViewMode: String { case month, week, timeline }
    enum RequirementsMode: String { case aggregated, breakdown }

    private let folderPathKey = "MarkdownCalendar.folderPath"
    private var folderMonitor: DispatchSourceFileSystemObject?
    private var monitoredFD: Int32 = -1
    private var debounceTask: Task<Void, Never>?

    init() {
        restoreFromPath()
    }

    // MARK: - Public actions

    func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Select a folder of markdown files"
        panel.prompt = "Open"
        if panel.runModal() == .OK, let url = panel.url {
            UserDefaults.standard.set(url.path, forKey: folderPathKey)
            setFolder(url)
        }
    }

    func reload() { loadEntries() }

    func disconnect() {
        stopMonitoring()
        UserDefaults.standard.removeObject(forKey: folderPathKey)
        folderURL = nil
        entries = []
    }

    func revealInFinder(_ entry: Entry) {
        NSWorkspace.shared.activateFileViewerSelecting([entry.url])
    }

    func openInDefaultEditor(_ entry: Entry) {
        NSWorkspace.shared.open(entry.url)
    }

    // MARK: - Derived data

    func entries(on day: Date) -> [Entry] {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: day)
        return entries
            .filter { cal.isDate($0.date, inSameDayAs: dayStart) }
            .filter { filterTag == nil || $0.tags.contains(filterTag!) }
            .sorted(by: Entry.compareForDay)
    }

    func entriesInWeek(_ anchor: Date, weekStartsOn: Int = 2, includeWeekend: Bool = false) -> [Entry] {
        let weekStart = DateUtil.startOfWeek(anchor, weekStartsOn: weekStartsOn)
        let dayCount = includeWeekend ? 7 : 5
        let weekEnd = Calendar.current.date(byAdding: .day, value: dayCount, to: weekStart)!
        return entries
            .filter { $0.date >= weekStart && $0.date < weekEnd }
            .filter { filterTag == nil || $0.tags.contains(filterTag!) }
    }

    var allTagsWithCounts: [(String, Int)] {
        var counts: [String: Int] = [:]
        for e in entries {
            for t in e.tags { counts[t, default: 0] += 1 }
        }
        return counts.sorted { (a, b) in
            if a.value != b.value { return a.value > b.value }
            return a.key < b.key
        }.map { ($0.key, $0.value) }
    }

    // MARK: - CRUD

    /// Returns the relative paths of the newly-written files.
    @discardableResult
    func createEntries(
        title: String,
        date: Date,
        includeTime: Bool,
        endDate: Date?,
        tags: [String],
        body: String,
        requirements: [String],
        subfolder: String?,
        recurrenceUntil: Date?
    ) throws -> [String] {
        guard folderURL != nil else { throw NSError(domain: "MdCal", code: 1, userInfo: [NSLocalizedDescriptionKey: "No folder open"]) }

        let occurrences = buildOccurrences(start: date, until: recurrenceUntil)
        var written: [String] = []

        for occDate in occurrences {
            var occEnd: Date? = nil
            if let endDate {
                let durationSec = endDate.timeIntervalSince(date)
                occEnd = occDate.addingTimeInterval(durationSec)
            }
            let markdown = MarkdownComposer.compose(
                title: title,
                date: occDate,
                includeTime: includeTime,
                endDate: occEnd,
                tags: tags,
                body: body,
                requirements: requirements,
                extraFields: []
            )
            let datePrefix = formatDatePrefix(occDate)
            let stem = "\(datePrefix)-\(slugify(title))"
            let dirURL = subfolderURL(subfolder)
            try ensureDirectoryExists(dirURL)
            let filename = pickAvailableFilename(in: dirURL, stem: stem)
            let fileURL = dirURL.appendingPathComponent(filename)
            try markdown.write(to: fileURL, atomically: true, encoding: .utf8)
            let rel = subfolder.flatMap { $0.isEmpty ? nil : $0 }.map { "\($0)/\(filename)" } ?? filename
            written.append(rel)
        }

        loadEntries()
        if let firstDate = occurrences.first {
            selectedDate = DateUtil.startOfDay(firstDate)
            if !DateUtil.sameMonth(firstDate, displayedMonth) { displayedMonth = firstDate }
        }
        return written
    }

    func updateEntry(
        _ original: Entry,
        title: String,
        date: Date,
        includeTime: Bool,
        endDate: Date?,
        tags: [String],
        body: String,
        requirements: [String]
    ) throws {
        let extras = original.frontMatter
            .filter { !["title", "date", "tags", "end", "end_date", "duration", "created", "published"].contains($0.key.lowercased()) }
            .map { ($0.key, $0.value) }
        let markdown = MarkdownComposer.compose(
            title: title, date: date, includeTime: includeTime,
            endDate: endDate, tags: tags, body: body,
            requirements: requirements, extraFields: extras
        )
        try markdown.write(to: original.url, atomically: true, encoding: .utf8)
        loadEntries()
        selectedDate = DateUtil.startOfDay(date)
        if !DateUtil.sameMonth(date, displayedMonth) { displayedMonth = date }
    }

    func deleteEntry(_ entry: Entry) throws {
        try FileManager.default.removeItem(at: entry.url)
        loadEntries()
    }

    func subfolders() -> [String] {
        guard let folderURL else { return [""] }
        let fm = FileManager.default
        var found: Set<String> = [""]
        if let enumerator = fm.enumerator(at: folderURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            for case let url as URL in enumerator {
                if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    let rel = url.path.replacingOccurrences(of: folderURL.path + "/", with: "")
                    if !rel.contains("/.") { found.insert(rel) }
                }
            }
        }
        return found.sorted()
    }

    // MARK: - Folder restore (no sandbox, just a path)

    private func setFolder(_ url: URL) {
        stopMonitoring()
        folderURL = url
        loadEntries()
        startMonitoring(url: url)
    }

    private func restoreFromPath() {
        guard let path = UserDefaults.standard.string(forKey: folderPathKey),
              !path.isEmpty else { return }
        let url = URL(fileURLWithPath: path, isDirectory: true)
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue {
            setFolder(url)
        } else {
            // Folder was moved or deleted; clear so the user can pick again
            UserDefaults.standard.removeObject(forKey: folderPathKey)
        }
    }

    // MARK: - Scanning

    func loadEntries() {
        guard let folderURL else { return }
        isLoading = true
        let url = folderURL
        Task.detached(priority: .userInitiated) {
            let scanned = Self.scan(folder: url)
            await self.applyScannedEntries(scanned)
        }
    }

    private func applyScannedEntries(_ scanned: [Entry]) {
        self.entries = scanned.sorted { $0.date < $1.date }
        self.isLoading = false
    }

    private nonisolated static func scan(folder: URL) -> [Entry] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: folder,
            includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        var results: [Entry] = []
        for case let url as URL in enumerator {
            let ext = url.pathExtension.lowercased()
            guard ["md", "markdown", "mdown"].contains(ext) else { continue }
            guard let contents = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let parsed = FrontMatterParser.parse(contents)
            let dateStr = parsed.frontMatter["date"]
                ?? parsed.frontMatter["created"]
                ?? parsed.frontMatter["published"]
                ?? ""
            guard let (date, hasTime) = FrontMatterParser.parseDate(dateStr) else { continue }
            let title = parsed.frontMatter["title"]
                ?? url.deletingPathExtension().lastPathComponent

            // End time
            var endDate: Date? = nil
            if let endStr = parsed.frontMatter["end"]
                ?? parsed.frontMatter["end_date"]
                ?? parsed.frontMatter["endDate"] {
                if let (e, _) = FrontMatterParser.parseDate(endStr), e > date {
                    endDate = e
                }
            }

            let tags = FrontMatterParser.parseTags(parsed.frontMatter["tags"])
            let (reqs, bodyWithout) = RequirementsParser.extract(from: parsed.body)

            let rel = url.path.replacingOccurrences(of: folder.path + "/", with: "")
            let mod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast

            let entry = Entry(
                id: rel,
                url: url,
                relpath: rel,
                title: title,
                date: date,
                endDate: endDate,
                hasTime: hasTime,
                tags: tags,
                body: bodyWithout,
                bodyFull: parsed.body,
                requirements: reqs,
                frontMatter: parsed.frontMatter,
                lastModified: mod
            )
            results.append(entry)
        }
        return results
    }

    // MARK: - File watching

    private func startMonitoring(url: URL) {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        monitoredFD = fd
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend, .rename, .delete],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor in
                self?.debounceReload()
            }
        }
        source.setCancelHandler { [weak self] in
            Task { @MainActor in
                if let f = self?.monitoredFD, f >= 0 {
                    close(f)
                    self?.monitoredFD = -1
                }
            }
        }
        source.resume()
        folderMonitor = source
    }

    private func debounceReload() {
        debounceTask?.cancel()
        debounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            self?.loadEntries()
        }
    }

    private func stopMonitoring() {
        folderMonitor?.cancel()
        folderMonitor = nil
    }

    // No deinit needed — EntryStore lives for the app's lifetime.
    // stopMonitoring() handles cleanup explicitly via disconnect().

    // MARK: - Helpers

    private func subfolderURL(_ subfolder: String?) -> URL {
        guard let folderURL else { fatalError("no folder") }
        guard let s = subfolder, !s.isEmpty else { return folderURL }
        return s.split(separator: "/").reduce(folderURL) { $0.appendingPathComponent(String($1)) }
    }

    private func ensureDirectoryExists(_ url: URL) throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    private func pickAvailableFilename(in dir: URL, stem: String) -> String {
        let fm = FileManager.default
        var candidate = "\(stem).md"
        var n = 2
        while fm.fileExists(atPath: dir.appendingPathComponent(candidate).path) {
            candidate = "\(stem)-\(n).md"
            n += 1
        }
        return candidate
    }

    private func formatDatePrefix(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: d)
    }

    private func slugify(_ s: String) -> String {
        let lower = s.lowercased()
        var slug = ""
        var lastWasDash = false
        for ch in lower {
            if ch.isLetter || ch.isNumber {
                slug.append(ch)
                lastWasDash = false
            } else if !lastWasDash {
                slug.append("-")
                lastWasDash = true
            }
        }
        slug = slug.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        if slug.count > 60 { slug = String(slug.prefix(60)) }
        return slug.isEmpty ? "entry" : slug
    }

    private func buildOccurrences(start: Date, until: Date?) -> [Date] {
        guard let until else { return [start] }
        var occurrences: [Date] = []
        var cursor = start
        let cal = Calendar.current
        let endOfDayUntil = cal.date(bySettingHour: 23, minute: 59, second: 59, of: until) ?? until
        while cursor <= endOfDayUntil && occurrences.count < 520 {
            occurrences.append(cursor)
            cursor = cal.date(byAdding: .day, value: 7, to: cursor) ?? cursor.addingTimeInterval(7 * 86400)
        }
        return occurrences
    }
}
