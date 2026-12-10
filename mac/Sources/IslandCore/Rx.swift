import Foundation

/// A small wrapper over NSRegularExpression (ICU), so the Windows app's .NET patterns can be
/// used as they are: lookbehind, \p{L}, named groups, case-insensitive Vietnamese.
public struct RxMatch {
    let result: NSTextCheckingResult
    let ns: NSString
    public var range: NSRange { result.range }
    public var index: Int { result.range.location }
    public var length: Int { result.range.length }
    public var value: String { ns.substring(with: result.range) }
    public func group(_ i: Int) -> String? {
        guard i < result.numberOfRanges else { return nil }
        let r = result.range(at: i)
        return r.location == NSNotFound ? nil : ns.substring(with: r)
    }
    public func group(_ name: String) -> String? {
        let r = result.range(withName: name)
        return r.location == NSNotFound ? nil : ns.substring(with: r)
    }
}

public final class Rx {
    let re: NSRegularExpression
    public init(_ pattern: String, _ options: NSRegularExpression.Options = []) {
        re = try! NSRegularExpression(pattern: pattern, options: options)
    }
    public static func ci(_ pattern: String) -> Rx { Rx(pattern, [.caseInsensitive]) }

    public func match(_ s: String) -> RxMatch? {
        let ns = s as NSString
        return re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)).map { RxMatch(result: $0, ns: ns) }
    }
    public func matches(_ s: String) -> [RxMatch] {
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { RxMatch(result: $0, ns: ns) }
    }
    public func isMatch(_ s: String) -> Bool { match(s) != nil }
    /// Replaces every match with literal text.
    public func replace(_ s: String, _ with: String) -> String {
        let ns = s as NSString
        return re.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: ns.length),
                                           withTemplate: NSRegularExpression.escapedTemplate(for: with))
    }
}

extension String {
    /// .NET's Regex.IsMatch(text, pattern, IgnoreCase).
    func has(_ pattern: String, ci: Bool = true) -> Bool { Rx(pattern, ci ? [.caseInsensitive] : []).isMatch(self) }
    /// Text with a UTF-16 range taken out (indices from RxMatch), optionally something put in its place.
    func removing(_ r: NSRange, insert: String = "") -> String {
        (self as NSString).replacingCharacters(in: r, with: insert)
    }
    func trim(_ chars: String) -> String { trimmingCharacters(in: CharacterSet(charactersIn: chars)) }
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var utf16Count: Int { (self as NSString).length }
    func utf16Prefix(_ n: Int) -> String { (self as NSString).substring(to: max(0, min(n, utf16Count))) }
    func utf16Suffix(from n: Int) -> String { (self as NSString).substring(from: max(0, min(n, utf16Count))) }
    func utf16Slice(_ from: Int, _ to: Int) -> String { (self as NSString).substring(with: NSRange(location: from, length: max(0, to - from))) }
    /// Upper-cases the first letter, like the Windows app does with titles.
    var capitalisedFirst: String { isEmpty ? self : prefix(1).uppercased() + dropFirst() }
}

/// Calendar helpers (Monday = 1 … Sunday = 7, like ISO and the Windows app).
public enum Days {
    public static var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()
    public static func iso(_ date: Date) -> Int {
        let wd = calendar.component(.weekday, from: date)   // 1 = Sunday
        return wd == 1 ? 7 : wd - 1
    }
    public static func startOfDay(_ d: Date) -> Date { calendar.startOfDay(for: d) }
    public static func make(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date? {
        var c = DateComponents()
        c.year = y; c.month = m; c.day = d; c.hour = h; c.minute = mi
        return calendar.date(from: c)
    }
    public static func daysInMonth(_ y: Int, _ m: Int) -> Int {
        guard let d = make(y, m, 1), let r = calendar.range(of: .day, in: .month, for: d) else { return 31 }
        return r.count
    }
    public static func add(_ days: Int, to d: Date) -> Date { calendar.date(byAdding: .day, value: days, to: d)! }
    /// Whole days from a's day to b's day.
    public static func between(_ a: Date, _ b: Date) -> Int {
        calendar.dateComponents([.day], from: startOfDay(a), to: startOfDay(b)).day ?? 0
    }
    public static func minutesOfDay(_ d: Date) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
    public static func at(_ day: Date, minutes: Int) -> Date { startOfDay(day).addingTimeInterval(TimeInterval(minutes * 60)) }
    public static func year(_ d: Date) -> Int { calendar.component(.year, from: d) }
    public static func month(_ d: Date) -> Int { calendar.component(.month, from: d) }
    public static func day(_ d: Date) -> Int { calendar.component(.day, from: d) }
}
