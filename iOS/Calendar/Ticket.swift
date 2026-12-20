import Foundation

enum Category: String, Codable, CaseIterable {
    case flight = "航班"
    case rail = "火车"
    case hotel = "酒店"
    case movie = "电影"
    case credit = "信用卡还款"
    case loan = "贷款还款"
    case power = "电费"
    case gas = "燃气费"
    var fields: [String] {
        switch self {
        case .flight: return ["航班号", "出发机场", "到达机场", "航站楼", "座位"]
        case .rail: return ["车次", "出发站", "到达站", "车厢", "座位"]
        case .hotel: return ["酒店名称", "房型", "预订号"]
        case .movie: return ["片名", "影院", "影厅", "座位"]
        default: return ["机构", "金额", "账户尾号"]
        }
    }
    var symbol: String {
        switch self {
        case .flight: return "airplane"
        case .rail: return "tram"
        case .hotel: return "bed.double"
        case .movie: return "film"
        default: return "creditcard"
        }
    }
}

struct Ticket: Codable, Equatable {
    var category: Category
    var fields = [String: String]()
    static func parse(_ raw: String, day: Date) -> Entry {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var event = Entry(day: day)
        event.note = text
        event.title = String(text.prefix(48))
        if let found = Entry.parsed(text, relativeTo: day) {
            event.title = found.1
            event.start = found.0
        } else if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
            let time = detector.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))?.date,
            allowedDates.contains(time)
        {
            event.start = time
        }
        event.end = event.start.add(1, .hour)
        var kind: Category?
        if text.contains("航班") || text.contains("登机") {
            kind = .flight
        } else if text.contains("车次") || text.contains("火车") || text.contains("高铁") || text.contains("铁路") {
            kind = .rail
        } else if text.contains("酒店") || text.contains("入住") {
            kind = .hotel
        } else if text.contains("影院") || text.contains("电影") {
            kind = .movie
        } else if text.contains("信用卡") {
            kind = .credit
        } else if text.contains("贷款") {
            kind = .loan
        } else if text.contains("电费") {
            kind = .power
        } else if text.contains("燃气费") {
            kind = .gas
        }
        if let kind {
            var ticket = Ticket(category: kind)
            var code = ""
            if kind == .flight, let match = text.firstMatch(of: /[A-Z]{2}[0-9]{3,4}/) {
                code = String(match.0)
                ticket.fields["航班号"] = code
            } else if kind == .rail, let match = text.firstMatch(of: /[GCDZTK][0-9]{1,5}/) {
                code = String(match.0)
                ticket.fields["车次"] = code
            } else if kind.fields.contains("金额"), let match = text.firstMatch(of: /([0-9]+(?:\.[0-9]{1,2})?)\s*元/) {
                code = String(match.0)
                ticket.fields["金额"] = code
            }
            event.ticket = ticket
            event.title = kind.rawValue + (code.isEmpty ? "" : " " + code)
        }
        return event
    }
}
