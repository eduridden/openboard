import Foundation

/// A calendar date with no time zone, stored as `YYYY-MM-DD`.
public struct Day: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public let description: String

    /// `nil` unless `text` is a real date.
    public init?(_ text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard text.utf8.count == 10, parts.count == 3, parts.map(\.count) == [4, 2, 2],
              text.utf8.allSatisfy({ (48...57).contains($0) || $0 == 45 }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              DateComponents(calendar: Self.gregorian, year: year, month: month, day: day).isValidDate
        else { return nil }
        description = text
    }

    /// The day `date` falls on where the user is.
    public init(_ date: Date, in zone: TimeZone = .current) {
        var calendar = Self.gregorian
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        func pad(_ value: Int, _ width: Int) -> String {
            let digits = String(value)
            return String(repeating: "0", count: max(0, width - digits.count)) + digits
        }
        description = "\(pad(c.year!, 4))-\(pad(c.month!, 2))-\(pad(c.day!, 2))"
    }

    public static var today: Day { Day(.now) }

    /// Noon, so daylight saving changes can't push it onto a neighboring day.
    public var date: Date {
        let p = description.split(separator: "-").map { Int($0)! }
        var calendar = Self.gregorian
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))!
    }

    public func adding(days: Int) -> Day {
        var calendar = Self.gregorian
        calendar.timeZone = .current
        return Day(calendar.date(byAdding: .day, value: days, to: date)!)
    }

    public static func < (a: Day, b: Day) -> Bool { a.description < b.description }

    private static let gregorian = Calendar(identifier: .gregorian)

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let day = Day(text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "'\(text)' is not a date.")
        }
        self = day
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
