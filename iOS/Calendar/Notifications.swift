import Foundation
import UserNotifications

struct CalendarFailure: LocalizedError {
    var errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
struct NotificationPlan {
    let date: Date, entry: Entry, body: String
    var request: UNNotificationRequest {
        let c = UNMutableNotificationContent()
        c.title = entry.label
        c.body = body
        c.sound = .default
        c.categoryIdentifier = "calendar"
        c.userInfo = ["item": entry.id.uuidString]
        let components = greg.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return UNNotificationRequest(
            identifier: "\(entry.id)-\(date.timeIntervalSince1970)", content: c,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
    }
    static func build(_ items: [Entry], now: Date = Date()) -> [Self] {
        var plans = [Self]()
        for e in items {
            var day = max(now.midnight, e.start.midnight)
            let begin = day
            var count = 0
            let horizon = e.cycle == .never ? 0 : max(800, e.interval * 370)
            // For sparse annual dates, skip entire years instead of scanning every day.
            if e.cycle == .yearly {
                let aligned = (day.y - e.start.y + e.interval - 1) / e.interval
                day = e.start.midnight.add(aligned * e.interval, .year)
            }
            while count < 60 && (e.cycle == .yearly || begin.days(to: day) <= horizon)
                && day <= allowedDates.upperBound
            {
                if let until = e.until, day > until { break }
                if e.begins(on: day) {
                    let occurrence = e.occurrence(day)
                    let start = e.allDay ? day.at(e.minute) : occurrence.begin
                    var dates = Set<Date>()
                    if e.reminder >= 0 {
                        dates.insert(start.add(-e.reminder, .minute))
                        if e.allDay && e.advance { dates.insert(start.add(-3)) }
                    }
                    if e.alarm { dates.insert(start) }
                    if e.timer && !e.allDay { dates.insert(start.add(-5, .minute)) }
                    for fire in dates where fire > now {
                        let message =
                            (e.timer && fire == start.add(-5, .minute) ? "还有 5 分钟 · " : "") + day.short + " "
                            + occurrence.period + " " + e.place
                        plans.append(Self(date: fire, entry: e, body: message))
                        count += 1
                    }
                }
                if e.cycle == .never { break }
                switch e.cycle {
                case .yearly: day = e.start.midnight.add(day.y - e.start.y + e.interval, .year)
                case .weekly where e.start.days(to: day) % (7 * e.interval) == 0: day = day.add(7 * e.interval)
                case .daily where e.start.days(to: day) % e.interval == 0: day = day.add(e.interval)
                default: day = day.add(1)
                }
            }
        }
        return Array(plans.sorted { $0.date < $1.date }.prefix(60))
    }
}

struct FestivalPreferences: Codable, Equatable {
    var holidays = false
    var terms = false
    var minute = 9 * 60
    var enabled: Bool { holidays || terms }
}

struct FestivalPlan {
    let date: Date
    let title: String
    var id: String { "festival-\(date.key)" }
    var request: UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "今天是" + title
        content.body = date.label + " · 农历" + Almanac.shared.info(date).title
        content.sound = .default
        content.userInfo = ["festivalDay": date.key]
        let parts = greg.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return UNNotificationRequest(
            identifier: id, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
    }

    // Remember scheduled times even after the user clears Notification Center.
    static func build(
        _ preferences: FestivalPreferences, now: Date, planned: [String: Date],
        calendar: Almanac = .shared
    ) -> [Self] {
        guard preferences.enabled, (0..<1440).contains(preferences.minute) else { return [] }
        var plans = [Self]()
        for i in 0..<366 {
            let day = now.midnight.add(i)
            guard allowedDates.contains(day) else { break }
            let info = calendar.info(day)
            var names = [String]()
            if preferences.terms && !info.term.isEmpty { names.append(info.term) }
            if preferences.holidays {
                if info.term == "清明" {
                    names = ["清明节"]
                }
                names += info.holiday.components(separatedBy: "、").filter { !$0.isEmpty && !names.contains($0) }
            }
            guard !names.isEmpty else { continue }
            var date = day.at(preferences.minute)
            if i == 0 {
                let old = planned["festival-\(day.key)"]
                if let old, old <= now { continue }
                if date <= now {
                    // Catch up once after enabling late or returning beyond the queued horizon.
                    let soon = Date(timeIntervalSince1970: floor(now.timeIntervalSince1970) + 6)
                    date = min(old ?? soon, soon)
                    if date.key != day.key { continue }
                }
            }
            plans.append(Self(date: date, title: names.joined(separator: "、")))
            if plans.count == 24 { break }
        }
        return plans
    }
}

enum ReminderQueue {
    static func requests(_ entries: [NotificationPlan], _ holidays: [FestivalPlan], snoozes: Int)
        -> [UNNotificationRequest]
    {
        var requests = [UNNotificationRequest]()
        var personal = entries[...]
        var festivals = holidays[...]
        let limit = min(60, max(0, 64 - snoozes))
        while requests.count < limit && (!personal.isEmpty || !festivals.isEmpty) {
            if let next = personal.first, next.date <= (festivals.first?.date ?? .distantFuture) {
                requests.append(personal.removeFirst().request)
            } else {
                requests.append(festivals.removeFirst().request)
            }
        }
        return requests
    }
}
