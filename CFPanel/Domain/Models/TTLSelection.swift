import Foundation

nonisolated enum TTLSelection {
    private static let titles: [(seconds: Int, title: String)] = [
        (1, "Auto"),
        (120, "2 min"),
        (300, "5 min"),
        (3_600, "1 Hour"),
        (86_400, "1 Day")
    ]

    static func title(for seconds: Int) -> String {
        titles.first { $0.seconds == seconds }?.title ?? "\(seconds)s"
    }

    /// The selectable values, plus the current one when it was set to something else in the dashboard.
    static func options(including current: Int) -> [Int] {
        let options = titles.map(\.seconds)
        return options.contains(current) ? options : (options + [current]).sorted()
    }
}
