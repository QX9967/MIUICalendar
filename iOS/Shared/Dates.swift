import Foundation

var greg: Calendar { Calendar(identifier: .gregorian) }
let cn = Locale(identifier: "zh_CN")
let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
let allowedDates = Date.make(1901, 1, 1)...Date.make(2100, 12, 31).add(1).addingTimeInterval(-1)

extension Date {
    static func make(_ y: Int, _ m: Int, _ d: Int) -> Date {
        greg.date(from: DateComponents(year: y, month: m, day: d))!
    }
    var midnight: Date { greg.startOfDay(for: self) }
    var y: Int { greg.component(.year, from: self) }
    var m: Int { greg.component(.month, from: self) }
    var d: Int { greg.component(.day, from: self) }
    var w: Int { greg.component(.weekday, from: self) - 1 }
    var first: Date { .make(y, m, 1) }
    var key: Int { y * 10000 + m * 100 + d }
    var short: String { "\(m)月\(d)日" }
    var label: String { "\(y)年\(short) 周\(weekdays[w])" }
    var clock: String {
        String(format: "%02d:%02d", greg.component(.hour, from: self), greg.component(.minute, from: self))
    }
    var clipped: Date { min(max(self, allowedDates.lowerBound), allowedDates.upperBound) }
    func add(_ count: Int, _ component: Calendar.Component = .day) -> Date {
        greg.date(byAdding: component, value: count, to: self) ?? self
    }
    func days(to end: Date) -> Int { greg.dateComponents([.day], from: midnight, to: end.midnight).day ?? 0 }
    func at(_ minutes: Int) -> Date {
        greg.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: self) ?? self
    }
    func week(_ start: Int) -> Date { midnight.add(-((w - start + 7) % 7)) }
    func grid(_ start: Int) -> [Date] {
        let base = first.week(start)
        let count = (base.days(to: first.add(1, .month)) + 6) / 7 * 7
        return (0..<count).map { base.add($0) }
    }
    var chinese: DateComponents {
        let calendar = Calendar(identifier: .chinese)
        let keys: Set<Calendar.Component> = [.year, .month, .day, .isLeapMonth]
        let current = calendar.dateComponents(keys, from: at(720))
        // Some ICU versions report day 0 just before a new moon near midnight.
        // Use the preceding month's final day rather than exposing an invalid index.
        if current.day == 0 {
            var prior = calendar.dateComponents(keys, from: add(-1).at(720))
            prior.day = min(30, (prior.day ?? 29) + 1)
            return prior
        }
        return current
    }
}

struct DayInfo {
    let lunar: String, month: String, cycle: String, holiday: String, term: String, flag: String
    var title: String { month + lunar }
    var small: String { lunar == "初一" ? month : lunar }
    var festival: String { term.isEmpty ? holiday : term }
    var caption: String { festival.isEmpty ? small : String(festival.prefix(4)) }
}
final class Almanac {
    static let shared = Almanac()
    struct Book: Decodable { let pairs: [[String]], index: [Int], solar: [String: String], lunar: [String: String] }
    struct Off: Decodable { let year: Int, freeday: [Int], workday: [Int] }
    private let book: Book
    private var flags = [Int: String]()
    private var extra = [Int: [String]]()
    private var years = Set<Int>()
    private var terms = [Int: [Int: String]]()
    private var cache = [Int: DayInfo]()
    private let lock = NSRecursiveLock()
    static func load<T: Decodable>(_ name: String) -> T {
        let url = Bundle.main.url(forResource: name, withExtension: "json")!
        return try! JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }
    init() {
        book = Self.load("Almanac")
        let times: [Off] = Self.load("DaysOff")
        for year in times {
            years.insert(year.year)
            let origin = Date.make(year.year, 1, 1)
            for d in year.freeday { flags[origin.add(d - 1).key] = "休" }
            for d in year.workday { flags[origin.add(d - 1).key] = "班" }
        }
    }
    func hasDaysOff(_ year: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return years.contains(year)
    }
    // All keys use local civil dates. Only replace complete, validated years.
    func install(year: Int, daysOff: [Int: String]?, solar: [Int: String]?, festivals: [Int: [String]]?) {
        lock.lock()
        defer { lock.unlock() }
        if let daysOff {
            years.insert(year)
            flags = flags.filter { $0.key / 10000 != year }
            flags.merge(daysOff) { _, new in new }
        }
        if let solar { terms[year] = solar }
        if let festivals {
            extra = extra.filter { $0.key / 10000 != year }
            extra.merge(festivals) { _, new in new }
        }
        cache = cache.filter { $0.key / 10000 != year }
    }
    func advice(_ date: Date) -> [String] {
        let n = Date.make(1901, 1, 1).days(to: date)
        guard book.index.indices.contains(n) else { return [] }
        return book.pairs[book.index[n]]
    }
    static let stems = Array("甲乙丙丁戊己庚辛壬癸"), branches = Array("子丑寅卯辰巳午未申酉戌亥"), animals = Array("鼠牛虎兔龙蛇马羊猴鸡狗猪")
    static func pillar(_ i: Int) -> String {
        String(stems[(i % 10 + 10) % 10]) + String(branches[(i % 12 + 12) % 12])
    }
    static func year(_ i: Int) -> String { pillar(i) + String(animals[(i % 12 + 12) % 12]) + "年" }
    static let solarTerms = [
        "小寒", "大寒", "立春", "雨水", "惊蛰", "春分", "清明", "谷雨", "立夏", "小满", "芒种", "夏至", "小暑", "大暑", "立秋", "处暑", "白露", "秋分",
        "寒露", "霜降", "立冬", "小雪", "大雪", "冬至",
    ]
    // Solve apparent solar longitude for each 15-degree crossing, then select the Beijing civil day.
    static func crossings(_ y: Int) -> [Int: String] {
        var dates = [Int: String]()
        var cal = greg
        cal.timeZone = TimeZone(secondsFromGMT: 28800)!
        for (i, name) in solarTerms.enumerated() {
            var t = Double(y - 2000) * 365.2422 + 5 + Double(i) * 15.22
            let target = 285.0 + Double(i) * 15
            for _ in 0..<4 {
                let r = Double.pi / 180
                let a = (357.52911 + 0.98560028 * t) * r
                let c = 1.9146 * sin(a) + 0.019993 * sin(2 * a) + 0.000289 * sin(3 * a)
                let lambda = 280.46646 + 0.98564736 * t + c - 0.00569 - 0.00478 * sin((125.04 - 0.052954 * t) * r)
                let delta = target - lambda
                t += (delta - (delta / 360).rounded() * 360) / 0.98564736
            }
            let instant = Date(timeIntervalSince1970: 946_728_000 + t * 86400 - 69)
            dates[cal.component(.month, from: instant) * 100 + cal.component(.day, from: instant)] = name
        }
        return dates
    }
    func info(_ date: Date) -> DayInfo {
        lock.lock()
        defer { lock.unlock() }
        let key = date.key
        if let stored = cache[key] { return stored }
        let l = date.chinese
        let lm = l.month ?? 1
        let ld = l.day ?? 1
        let ly = (l.year ?? 1) - 1
        let month =
            (l.isLeapMonth == true ? "闰" : "") + ["正", "二", "三", "四", "五", "六", "七", "八", "九", "十", "冬", "腊"][lm - 1]
            + "月"
        let lunar =
            ld == 20
            ? "二十" : ld == 30 ? "三十" : ["初", "十", "廿"][(ld - 1) / 10] + String(Array("一二三四五六七八九十")[(ld - 1) % 10])
        let cycle =
            Self.year(ly) + " " + Self.pillar(ly * 12 + lm + 1) + "月 "
            + Self.pillar(Date.make(2000, 1, 7).days(to: date)) + "日"
        let md = key % 10000
        if terms[date.y] == nil { terms[date.y] = Self.crossings(date.y) }
        let term = terms[date.y]?[md] ?? ""
        var names = [String]()
        if lm == 12 && ld >= 29 && date.add(1).chinese.month == 1 { names.append("除夕") }
        if l.isLeapMonth != true, let name = book.lunar[String(lm * 100 + ld)] { names.append(name) }
        if date.w == 0 && date.m == 5 && (8...14).contains(date.d) { names.append("母亲节") }
        if date.w == 0 && date.m == 6 && (15...21).contains(date.d) { names.append("父亲节") }
        if let name = book.solar[String(md)] { names.append(name) }
        if md == 1224 { names.append("平安夜") }
        for name in extra[key] ?? [] where !names.contains(name) { names.append(name) }
        let holiday = names.joined(separator: "、")
        let result = DayInfo(
            lunar: lunar, month: month, cycle: cycle, holiday: holiday, term: term, flag: flags[key] ?? "")
        if cache.count > 3000 { cache.removeAll(keepingCapacity: true) }
        cache[key] = result
        return result
    }
    func upcoming(_ from: Date, count: Int = 3) -> [(Date, String)] {
        var list = [(Date, String)]()
        for i in 0..<70 {
            let date = from.add(i)
            if !allowedDates.contains(date) { break }
            let day = info(date)
            for title in [day.term, day.holiday] where !title.isEmpty {
                list.append((date, title))
                if list.count == count { return list }
            }
        }
        return list
    }
}
