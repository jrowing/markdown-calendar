// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MarkdownCalendar",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "MarkdownCalendar", targets: ["MarkdownCalendar"])
    ],
    targets: [
        .executableTarget(
            name: "MarkdownCalendar",
            path: "Sources/MarkdownCalendar"
        )
    ]
)
