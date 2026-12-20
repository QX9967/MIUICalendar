import Foundation

// The public calendars are data only. Never import descriptions, URLs or alarms.
struct FestivalFeed {
    struct Record: Codable, Equatable {
        let key: Int
        let name: String
    }
    struct Schedule: Decodable {
        struct Day: Decodable {
            let date: String, isOffDay: Bool
        }
        let year: Int, papers: [String], days: [Day]
    }
    static func civil(_ key: Int, year: Int) -> Date? {
        guard (1901...2100).contains(year), key / 10000 == year,
            (1...12).contains(key / 100 % 100), (1...31).contains(key % 100)
        else { return nil }
        let date = Date.make(year, key / 100 % 100, key % 100)
        return date.key == key ? date : nil
    }
    static func schedule(_ data: Data, year: Int) -> [Int: String]? {
        guard data.count < 100_000, let source = try? JSONDecoder().decode(Schedule.self, from: data),
            source.year == year, (20...75).contains(source.days.count),
            source.papers.contains(where: { URL(string: $0)?.host == "www.gov.cn" })
        else { return nil }
        var flags = [Int: String]()
        for item in source.days {
            guard item.date.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}/) != nil,
                let key = Int(item.date.replacingOccurrences(of: "-", with: "")),
                civil(key, year: year) != nil, flags[key] == nil
            else { return nil }
            flags[key] = item.isOffDay ? "休" : "班"
        }
        let days = flags.filter { $0.value == "休" }.keys.map { $0 % 10000 }
        guard [101, 501, 1001].allSatisfy(days.contains),
            days.filter({ (115...225).contains($0) }).count >= 5,
            days.contains(where: { (403...406).contains($0) }),
            days.contains(where: { (526...625).contains($0) }),
            days.filter({ (1001...1008).contains($0) }).count >= 5
        else { return nil }
        return flags
    }

    static func records(_ data: Data) -> [Record] {
        guard data.count <= 1_000_000, let text = String(data: data, encoding: .utf8),
            text.hasPrefix("BEGIN:VCALENDAR"),
            text.trimmingCharacters(in: .whitespacesAndNewlines).hasSuffix("END:VCALENDAR")
        else { return [] }
        var records = [Record]()
        for block in text.components(separatedBy: "BEGIN:VEVENT").dropFirst() {
            let lines = block.split(whereSeparator: \.isNewline)
            guard lines.contains("END:VEVENT"),
                let start = lines.first(where: { $0.hasPrefix("DTSTART;VALUE=DATE:") })?.dropFirst(
                    "DTSTART;VALUE=DATE:".count),
                start.count == 8, let key = Int(start), civil(key, year: key / 10000) != nil,
                let raw = lines.first(where: { $0.hasPrefix("SUMMARY:『") })?.dropFirst("SUMMARY:『".count),
                let end = raw.firstIndex(of: "』")
            else { continue }
            let name = String(raw[..<end].prefix(while: { $0 != "·" }))
            records.append(Record(key: key, name: name))
        }
        return records
    }
    static func terms(_ rows: [Record], year: Int) -> [Int: String]? {
        let local = Almanac.crossings(year)
        guard rows.count == 24 else { return nil }
        var result = [Int: String]()
        for row in rows {
            guard let day = civil(row.key, year: year), let md = local.first(where: { $0.value == row.name })?.key,
                abs(day.days(to: .make(year, md / 100, md % 100))) <= 1
            else { return nil }
            result[row.key % 10000] = row.name
        }
        return result.keys.sorted().compactMap { result[$0] } == Almanac.solarTerms ? result : nil
    }
    // Keep a curated vocabulary so arbitrary feed text never becomes a notification.
    static let accepted: Set<String> = [
        "元旦", "春节", "端午节", "国庆节", "劳动节", "北方小年", "南方小年", "寒食节", "上巳节", "寒衣节", "下元节", "花朝节", "社日节",
        "香港回归纪念日", "中国航天日", "中国医师节", "中国农民丰收节", "烈士纪念日", "国家宪法日", "世界环境日",
        "全民国家安全教育日", "全国防灾减灾日", "全国助残日", "中国旅游日", "文化和自然遗产日", "国际禁毒日",
        "全国生态日", "全民国防教育日", "世界粮食日", "全国消防日", "世界艾滋病日", "全国交通安全日",
    ]
    static func festivals(_ rows: [Record], year: Int) -> [Int: [String]]? {
        guard (12...accepted.count).contains(rows.count), Set(rows.map(\.name)).count == rows.count else {
            return nil
        }
        var names = [Int: [String]]()
        for row in rows {
            guard accepted.contains(row.name), civil(row.key, year: year) != nil else { return nil }
            names[row.key, default: []].append(row.name)
        }
        guard names[year * 10000 + 101]?.contains("元旦") == true,
            names[year * 10000 + 501]?.contains("劳动节") == true,
            names[year * 10000 + 1001]?.contains("国庆节") == true
        else { return nil }
        return names
    }
}

struct FestivalArchive: Codable {
    struct Annual: Codable, Equatable {
        var schedule: Data?
        var terms: [FestivalFeed.Record]?
        var names: [FestivalFeed.Record]?
        func install(_ year: Int, into calendar: Almanac) {
            guard (1901...2100).contains(year) else { return }
            calendar.install(
                year: year, daysOff: schedule.flatMap { FestivalFeed.schedule($0, year: year) },
                solar: terms.flatMap { FestivalFeed.terms($0, year: year) },
                festivals: names.flatMap { FestivalFeed.festivals($0, year: year) })
        }
    }
    var years = [Int: Annual]()
    var checked: Date?
    var updated = [String]()
    static func load(_ url: URL) -> Self {
        guard let bytes = try? Data(contentsOf: url), let archive = try? JSONDecoder().decode(Self.self, from: bytes)
        else { return Self() }
        return archive
    }
    func install(into calendar: Almanac = .shared) {
        for (year, value) in years { value.install(year, into: calendar) }
    }
    func needsUpdate(_ now: Date) -> Bool {
        guard let checked, checked <= now, checked.y == now.y else { return true }
        return now.timeIntervalSince(checked) >= (updated.isEmpty ? 3600 : 86400)
    }

    static func download(_ address: String) async -> Data? {
        guard let url = URL(string: address) else { return nil }
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        do {
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            let (bytes, response) = try await session.bytes(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200, response.url?.scheme == "https",
                response.url?.host == url.host, response.expectedContentLength <= 1_000_000
            else { return nil }
            var result = Data()
            for try await byte in bytes {
                guard result.count < 1_000_000 else { return nil }
                result.append(byte)
            }
            return result
        } catch { return nil }
    }
    static func off(_ year: Int) async -> Data? {
        for prefix in [
            "https://raw.githubusercontent.com/NateScarlet/holiday-cn/master/",
            "https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master/",
        ] {
            if let data = await download(prefix + "\(year).json"), FestivalFeed.schedule(data, year: year) != nil {
                return data
            }
        }
        return nil
    }
    func sync(now: Date, url: URL) async throws -> Self {
        let base = "https://yangh9.github.io/ChinaCalendar/cal_"
        async let names = Self.download(base + "festival.ics")
        async let terms = Self.download(base + "solarTerm.ics")
        async let current = Self.off(now.y)
        async let next = Self.off(now.y + 1)
        let schedule = await [current, next]
        let festivalList = FestivalFeed.records(await names ?? Data()).filter {
            FestivalFeed.accepted.contains($0.name)
        }
        let solarList = FestivalFeed.records(await terms ?? Data())
        var result = self
        result.checked = now
        result.updated = []
        for i in 0...1 {
            let year = now.y + i
            var data = years[year] ?? Annual()
            if let days = schedule[i] {
                data.schedule = days
                result.updated.append("\(year)休班")
            }
            let holidays = festivalList.filter { $0.key / 10000 == year }
            if FestivalFeed.festivals(holidays, year: year) != nil {
                data.names = holidays
                result.updated.append("\(year)节日")
            }
            let solar = solarList.filter { $0.key / 10000 == year }
            if FestivalFeed.terms(solar, year: year) != nil {
                data.terms = solar
                result.updated.append("\(year)节气")
            }
            result.years[year] = data
        }
        try JSONEncoder().encode(result).write(to: url, options: .atomic)
        return result
    }
}
