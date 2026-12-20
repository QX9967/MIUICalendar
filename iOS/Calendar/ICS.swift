import Foundation
import UniformTypeIdentifiers

struct ICS {
    static let type = UTType(filenameExtension: "ics") ?? .plainText
    static func read(_ data: Data) throws -> [Entry] {
        guard data.count <= 5_000_000, let string = String(data: data, encoding: .utf8) else {
            throw CalendarFailure("仅支持 5 MB 以内的 UTF-8 日历文件。")
        }
        let lines = string.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n ", with: "")
            .replacingOccurrences(of: "\n\t", with: "")
        var entries = [Entry]()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.isLenient = false
        func parse(_ pair: (String, String)?) -> Date? {
            guard let (key, v) = pair else { return nil }
            let utc = v.hasSuffix("Z")
            let raw = utc ? String(v.dropLast()) : v
            let zone = key.components(separatedBy: "TZID=").dropFirst().first?.components(separatedBy: ";").first
            formatter.timeZone =
                utc ? TimeZone(secondsFromGMT: 0) : zone.flatMap(TimeZone.init(identifier:)) ?? .current
            formatter.dateFormat =
                raw.count == 8 ? "yyyyMMdd" : raw.count == 13 ? "yyyyMMdd'T'HHmm" : "yyyyMMdd'T'HHmmss"
            return formatter.date(from: raw)
        }
        for segment in lines.components(separatedBy: "BEGIN:VEVENT").dropFirst() {
            guard segment.contains("END:VEVENT") else { throw CalendarFailure("日历文件不完整。") }
            var map = [String: (String, String)]()
            var skipped = [Int]()
            for l in segment.components(separatedBy: "END:VEVENT")[0].split(separator: "\n") {
                if l == "BEGIN:VALARM" { break }
                guard let i = l.firstIndex(of: ":") else { continue }
                let name = String(l[..<i])
                let value = String(l[l.index(after: i)...])
                if name.hasPrefix("EXDATE") {
                    for raw in value.split(separator: ",") {
                        guard let skip = parse((name, String(raw))) else { throw CalendarFailure("重复例外日期无效。") }
                        skipped.append(skip.key)
                    }
                } else {
                    map[name.components(separatedBy: ";")[0]] = (name, value)
                }
            }
            func value(_ key: String) -> String {
                (map[key]?.1 ?? "").replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(
                    of: "\\,", with: ","
                ).replacingOccurrences(of: "\\;", with: ";").replacingOccurrences(of: "\\\\", with: "\\")
            }
            guard let start = parse(map["DTSTART"]), allowedDates.contains(start) else {
                throw CalendarFailure("日程起始日期无效或超出范围。")
            }
            var e = Entry(day: start)
            e.excludes = skipped
            e.reminder = -1
            e.title = value("SUMMARY").isEmpty ? "无标题" : value("SUMMARY")
            e.start = start
            e.note = value("DESCRIPTION")
            e.place = value("LOCATION")
            e.allDay = value("DTSTART").count == 8
            if map["DTEND"] != nil && parse(map["DTEND"]) == nil { throw CalendarFailure("日程结束日期无效。") }
            let end = parse(map["DTEND"]) ?? (e.allDay ? start.add(1) : start.add(1, .hour))
            e.end = e.allDay ? end.add(-1) : end
            guard e.end >= start else { throw CalendarFailure("日程结束时间无效。") }
            for rule in value("RRULE").split(separator: ";") {
                let parts = rule.split(separator: "=")
                guard parts.count == 2 else { throw CalendarFailure("重复格式无效。") }
                let v = String(parts[1])
                switch parts[0] {
                case "FREQ":
                    guard
                        let c = ["DAILY": Cycle.daily, "WEEKLY": .weekly, "MONTHLY": .monthly, "YEARLY": .yearly][v]
                    else { throw CalendarFailure("暂不支持此重复类型。") }
                    e.cycle = c
                case "INTERVAL":
                    guard let n = Int(v), (1...30).contains(n) else { throw CalendarFailure("重复间隔须在 1 到 30 之间。") }

                    e.interval = n
                case "UNTIL":
                    guard let end = parse(("", v)) else { throw CalendarFailure("重复结束日期无效。") }
                    e.until = end
                default: throw CalendarFailure("此文件包含复杂重复规则，请使用系统日历导入。")
                }
            }
            if map["RECURRENCE-ID"] != nil || map["RDATE"] != nil { throw CalendarFailure("此文件包含重复例外，请使用系统日历导入。") }
            if let id = UUID(uuidString: value("UID")) { e.id = id }
            entries.append(e)
            if entries.count > 3000 { throw CalendarFailure("一次最多导入 3000 条日程。") }
        }
        guard !entries.isEmpty else { throw CalendarFailure("没有找到可导入的日程。") }
        return entries
    }
    static func export(_ items: [Entry]) -> Data {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        func stamp(_ d: Date, _ all: Bool = false) -> String {
            f.timeZone = all ? .current : TimeZone(secondsFromGMT: 0)
            f.dateFormat = all ? "yyyyMMdd" : "yyyyMMdd'T'HHmmss'Z'"
            return f.string(from: d)
        }
        func escape(_ v: String) -> String {
            v.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\r", with: "")
                .replacingOccurrences(of: "\n", with: "\\n").replacingOccurrences(of: ",", with: "\\,")
                .replacingOccurrences(of: ";", with: "\\;")
        }
        var rows = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Local//MIUI Calendar//ZH"]
        for e in items {
            let param = e.allDay ? ";VALUE=DATE:" : ":"
            rows += [
                "BEGIN:VEVENT", "UID:" + e.id.uuidString, "DTSTAMP:" + stamp(Date()), "SUMMARY:" + escape(e.label),
                "DTSTART" + param + stamp(e.start, e.allDay),
                "DTEND" + param + stamp(e.allDay ? e.end.add(1) : e.end, e.allDay), "LOCATION:" + escape(e.place),
                "DESCRIPTION:" + escape(e.note),
            ]
            if let freq = [Cycle.daily: "DAILY", .weekly: "WEEKLY", .monthly: "MONTHLY", .yearly: "YEARLY"][e.cycle] {
                var rule = "RRULE:FREQ=\(freq);INTERVAL=\(e.interval)"
                if let until = e.until {
                    rule += ";UNTIL=" + stamp(until.midnight.add(1).addingTimeInterval(-1), e.allDay)
                }
                rows.append(rule)
                for key in e.excludes {
                    rows.append(
                        "EXDATE" + param
                            + stamp(e.occurrence(.make(key / 10000, key / 100 % 100, key % 100)).begin, e.allDay))
                }
            }
            rows.append("END:VEVENT")
        }
        rows.append("END:VCALENDAR")
        return Data((rows.joined(separator: "\r\n") + "\r\n").utf8)
    }
}
