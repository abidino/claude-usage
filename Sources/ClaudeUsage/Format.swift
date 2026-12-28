import Foundation

/// Number and date formatting that follows the app language (tr_TR or en_US).
enum Fmt {
    private struct Set {
        let usd2, usd0, int, dec1, dec2: NumberFormatter
        let dayShort, dayLong, monthYear, time, hour: DateFormatter
    }
    nonisolated(unsafe) private static var current: Set = make()

    static func reset() { current = make() }

    private static func make() -> Set {
        let loc = L10n.locale
        func num(_ style: NumberFormatter.Style, _ minF: Int, _ maxF: Int) -> NumberFormatter {
            let f = NumberFormatter(); f.numberStyle = style; f.locale = loc
            if style == .currency { f.currencyCode = "USD"; f.currencySymbol = "$" }
            f.minimumFractionDigits = minF; f.maximumFractionDigits = maxF; return f
        }
        func date(_ template: String) -> DateFormatter {
            let f = DateFormatter(); f.locale = loc; f.setLocalizedDateFormatFromTemplate(template); return f
        }
        return Set(usd2: num(.currency, 2, 2), usd0: num(.currency, 0, 0), int: num(.decimal, 0, 0),
                   dec1: num(.decimal, 0, 1), dec2: num(.decimal, 2, 2),
                   dayShort: date("d MMM"), dayLong: date("EEEE d MMMM"), monthYear: date("MMMM yyyy"),
                   time: date("HH:mm"), hour: date("HH"))
    }

    /// $1,565 for big or whole amounts, $31.42 otherwise (separators follow the language).
    static func usd(_ v: Double) -> String {
        let whole = v.rounded() == v && v != 0
        return ((abs(v) >= 1000 || whole) ? current.usd0 : current.usd2).string(from: NSNumber(value: v)) ?? "$0"
    }
    static func usdShort(_ v: Double) -> String { (abs(v) >= 100 ? current.usd0 : current.usd2).string(from: NSNumber(value: v)) ?? "$0" }
    static func usdCents(_ v: Double) -> String { current.usd2.string(from: NSNumber(value: v)) ?? "$0" }
    static func count(_ v: Int) -> String { current.int.string(from: NSNumber(value: v)) ?? "\(v)" }
    static func factor(_ v: Double) -> String { current.dec2.string(from: NSNumber(value: v)) ?? "\(v)" }
    static func pct(_ v: Double) -> String {
        let n = current.int.string(from: NSNumber(value: Int((v * 100).rounded()))) ?? "0"
        return L10n.isTurkish ? "%" + n : n + "%"
    }

    /// 2.5B / 61.5M / 235.9K in English, 2,5 Mr / 61,5 Mn / 235,9 B in Turkish.
    static func tokens(_ v: Int) -> String {
        let d = Double(v)
        func f(_ x: Double) -> String { current.dec1.string(from: NSNumber(value: x)) ?? "\(x)" }
        let tr = L10n.isTurkish
        if d >= 1e9 { return f(d / 1e9) + (tr ? " Mr" : "B") }
        if d >= 1e6 { return f(d / 1e6) + (tr ? " Mn" : "M") }
        if d >= 1e3 { return f(d / 1e3) + (tr ? " B" : "K") }
        return count(v)
    }

    static func day(_ d: Date) -> String { current.dayShort.string(from: d) }
    static func dayLong(_ d: Date) -> String { current.dayLong.string(from: d) }
    static func month(_ d: Date) -> String { current.monthYear.string(from: d) }
    static func time(_ d: Date) -> String { current.time.string(from: d) }
    static func hour(_ d: Date) -> String { current.hour.string(from: d) }
    static func ago(_ ms: Double) -> String {
        let s = Int(Date().timeIntervalSince1970 - ms / 1000)
        if s < 60 { return T("just now", "az önce") }
        if s < 3600 { return T("\(s / 60) min ago", "\(s / 60) dk önce") }
        if s < 86400 { return T("\(s / 3600) h ago", "\(s / 3600) sa önce") }
        return T("\(s / 86400) d ago", "\(s / 86400) gün önce")
    }
}
