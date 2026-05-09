import Foundation

struct Entry: Identifiable, Hashable {
    let id: String          // relative path used as stable id
    let url: URL
    let relpath: String
    let title: String
    let date: Date
    let endDate: Date?
    let hasTime: Bool
    let tags: [String]
    let body: String                  // body without ## Requirements section
    let bodyFull: String              // body including ## Requirements
    let requirements: [String]
    let frontMatter: [String: String]
    let lastModified: Date

    static func == (lhs: Entry, rhs: Entry) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}
