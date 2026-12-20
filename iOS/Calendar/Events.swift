import Foundation

enum Kind: String, Codable, CaseIterable {
    case normal = "日程"
    case birthday = "生日"
    case anniversary = "纪念日"
    case countdown = "倒数日"
    var hint: String {
        switch self {
        case .normal: return "试着输入“明天14:00开会”"
        case .birthday: return "请输入寿星姓名"
        case .anniversary: return "请输入纪念内容"
        case .countdown: return "请输入倒数内容"
        }
    }
}
enum Cycle: String, Codable, CaseIterable {
    case never = "永不"
    case daily = "每天"
    case work = "工作日"
    case weekly = "每周"
    case monthly = "每月"
    case yearly = "每年"
    case lunar = "每年（农历）"
}
struct Entry: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind = Kind.normal
    var title = "", place = "", note = ""
    var start: Date, end: Date
    var allDay = false
    var cycle = Cycle.never
    var interval = 1
    var until: Date?
    var reminder = 10
    var advance = true, alarm = false, timer = false
    var minute = 600
    var color = 0
    var excludes = [Int]()
    var ticket: Ticket?
    var rosterStart: Date?
    var systemID: String?
    var source: String?

    var label: String { kind == .birthday ? title + "的生日" : title }
    var external: Bool { systemID != nil || source != nil }
    init(day: Date, hour: Int? = nil) {
        let now = Date()
        let soon = now.add(30, .minute)
        let n =
            hour.map { $0 * 60 }
            ?? (greg.component(.hour, from: soon) * 60 + (greg.component(.minute, from: soon) / 30) * 30)
        start = day.at(n)
        if hour == nil && now.key == day.key && soon.key != day.key { start = soon.at(n) }
        end = start.add(1, .hour)
    }
    mutating func setKind(_ k: Kind) {
        kind = k
        allDay = k != .normal
        cycle = (k == .birthday || k == .anniversary) ? .yearly : .never
        reminder = allDay ? 0 : 10
        color = Kind.allCases.firstIndex(of: k) ?? 0
        timer = false
        interval = 1
        until = nil
    }
    var validation: String? {
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "请填写\(kind.rawValue)内容" }
        if !allowedDates.contains(start) || !allowedDates.contains(end) { return "日期应在 1901 至 2100 年之间" }
        if !allDay && end <= start { return "结束时间必须晚于开始时间" }
        if allDay && end.midnight < start.midnight { return "结束日期不能早于开始日期" }
        if kind == .anniversary && start.midnight > Date().midnight { return "纪念日不能晚于今天" }
        if kind == .countdown && start.midnight < Date().midnight && cycle == .never { return "倒数日不能早于今天" }
        if let until, until.midnight < start.midnight { return "重复截止日不能早于开始日期" }
        return nil
    }
    // All-day end dates in the editor are inclusive.
    func begins(on day: Date) -> Bool {
        let day = day.midnight
        guard day >= start.midnight, !excludes.contains(day.key), until.map({ day <= $0.midnight }) ?? true else {
            return false
        }
        let step = max(1, interval)
        switch cycle {
        case .never: return day == start.midnight
        case .daily: return start.days(to: day) % step == 0
        case .weekly: return start.days(to: day) % (step * 7) == 0
        case .monthly: return day.d == start.d && ((day.y - start.y) * 12 + day.m - start.m) % step == 0
        case .yearly: return day.d == start.d && day.m == start.m && (day.y - start.y) % step == 0
        case .lunar:
            let a = start.chinese
            let b = day.chinese
            return a.day == b.day && a.month == b.month && a.isLeapMonth == b.isLeapMonth
        case .work:
            let flag = Almanac.shared.info(day).flag
            return flag == "班" || (flag.isEmpty && (1...5).contains(day.w))
        }
    }
    func occurrence(_ day: Date) -> Occurrence {
        let begin =
            allDay
            ? day.midnight : day.at(greg.component(.hour, from: start) * 60 + greg.component(.minute, from: start))
        let finish =
            allDay ? begin.add(start.days(to: end) + 1) : begin.addingTimeInterval(end.timeIntervalSince(start))
        return Occurrence(entry: self, begin: begin, finish: finish)
    }
    func instance(on date: Date) -> Occurrence? {
        let day = date.midnight
        if day < start.midnight { return nil }
        if let until, day > until.midnight.add(start.days(to: end)) { return nil }
        if cycle == .never {
            guard day <= end, !excludes.contains(start.key) else { return nil }
            let value = occurrence(start)
            return value.finish > day ? value : nil
        }
        for n in 0...max(0, start.days(to: end)) {
            let d = day.add(-n)
            if begins(on: d) {
                let v = occurrence(d)
                if v.finish > day { return v }
            }
        }
        return nil
    }
    static func parsed(_ text: String, relativeTo date: Date = Date()) -> (Date, String)? {
        guard
            let match = text.firstMatch(
                of: /^(今天|明天|后天)?\s*(上午|下午|晚上)?\s*([0-9]{1,2})(?:[:：点])([0-9]{1,2})?\s*(.+)$/),
            var h = Int(match.3), h < 24
        else { return nil }
        let minute = Int(match.4 ?? "0") ?? 0
        guard minute < 60 else { return nil }
        if match.2 == "下午" || match.2 == "晚上" { if h < 12 { h += 12 } }
        let base = match.1 == nil ? date : Date().add(match.1 == "明天" ? 1 : match.1 == "后天" ? 2 : 0)
        return (base.at(h * 60 + minute), String(match.5))
    }
}
struct Occurrence: Identifiable {
    let entry: Entry
    let begin, finish: Date
    var id: String { entry.id.uuidString + String(begin.key) }
    var period: String {
        if entry.allDay { return begin.days(to: finish) > 1 ? "\(begin.short) 至 \(finish.add(-1).short)" : "全天" }
        return begin.clock + " – " + (finish.key == begin.key ? "" : finish.short + " ") + finish.clock
    }
    var caption: String {
        switch entry.kind {
        case .anniversary: return "已 \(max(0,entry.start.days(to:Date()))) 天"
        case .countdown:
            let n = Date().days(to: begin)
            return n == 0 ? "就是今天" : n > 0 ? "还有 \(n) 天" : "已过 \(-n) 天"
        case .birthday: return "生日 · " + period
        default: return period
        }
    }
}
