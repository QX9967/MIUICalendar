import Foundation

var checks = 0
func check(_ value: Bool, _ name: String) {
    precondition(value, "Failed: \(name)")
    checks += 1
}
let date = Date.make(2026, 12, 20)
let book = Almanac.shared
check(date.w == 0, "Sunday")
check(date.grid(1).count == 35, "five weeks")
check(Date.make(2026, 8, 1).grid(1).count == 42, "six weeks")
check(date.grid(1)[0].key == 20_261_130, "leading")
check(date.grid(0)[0].key == 20_261_129, "Sunday start")
check(book.info(date).title == "冬月十二", "Chinese date")
check(book.info(date).cycle == "丙午马年 庚子月 戊辰日", "cycle")
check(book.info(date.add(2)).term == "冬至", "solstice")
check(book.info(Date.make(2027, 2, 6)).holiday == "春节", "spring festival")
check(book.info(Date.make(2026, 10, 10)).flag == "班", "work adjustment")
check(book.info(Date.make(2027, 1, 1)).flag == "休", "new year")
check(book.advice(date).count == 2, "almanac")
check(book.advice(.make(2100, 12, 31)).count == 2, "end")
check(book.advice(.make(1900, 12, 31)).isEmpty, "outside")
check(Entry.parsed("明天14:00开会")?.1 == "开会", "parse")
check(Entry.parsed("明天25:00开会") == nil, "invalid parse")
var e = Entry(day: date, hour: 23)
check(e.validation != nil, "empty")
e.title = "测试,会议;行程"
check(e.validation == nil, "valid")
check(e.instance(on: date.add(1)) == nil, "midnight")
e.end = e.start.add(2, .hour)
check(e.instance(on: date.add(1)) != nil, "overnight")
e.cycle = .weekly
check(e.instance(on: date.add(8)) != nil, "overnight repeat")
e.excludes = [date.add(7).key]
check(e.instance(on: date.add(8)) == nil, "skip once")
e.excludes = []
e.interval = 2
check(e.instance(on: date.add(7)) == nil, "biweekly")
e.until = date.add(15)
check(e.instance(on: date.add(28)) == nil, "end")
let decoded = try JSONDecoder().decode(Entry.self, from: JSONEncoder().encode(e))
check(decoded == e, "persistence")
let imported = try ICS.read(ICS.export([e]))
check(
    imported.count == 1 && imported[0].title == e.title && imported[0].start == e.start && imported[0].interval == 2,
    "ICS")
check((try? ICS.read(Data("bad".utf8))) == nil, "bad ICS")
var b = Entry(day: .make(2024, 2, 29))
b.setKind(.birthday)
b.title = "生日"
b.end = b.start
check(!b.begins(on: .make(2025, 2, 28)) && b.begins(on: .make(2028, 2, 29)), "leap day")
b.start = Date.make(2026, 2, 17)
b.end = b.start
b.cycle = .lunar
check(b.begins(on: .make(2027, 2, 6)), "lunar recurrence")
let plan = NotificationPlan.build([b], now: Date.make(2026, 2, 1))
check(plan.first?.date == Date.make(2026, 2, 14).at(600), "advance")
check(plan[1].date == Date.make(2026, 2, 17).at(600), "day of")
let train = Ticket.parse("铁路提醒：高铁G1234", day: date)
check(train.ticket?.fields["车次"] == "G1234", "train")
let bill = Ticket.parse("信用卡还款120.51元", day: date)
check(bill.ticket?.fields["金额"] == "120.51元", "credit")
check(Ticket.parse("航班CA1234", day: date).ticket?.fields["航班号"] == "CA1234", "flight")
e.excludes = [date.key]
let excluded = try ICS.read(ICS.export([e]))
check(excluded[0].excludes == e.excludes, "EXDATE")
b.start = Date.make(2024, 2, 29)
b.end = b.start
b.cycle = .yearly
let leapPlan = NotificationPlan.build([b], now: Date.make(2025, 1, 1))
check(leapPlan.first?.date == Date.make(2028, 2, 26).at(600), "leap year reminder")
e.start = Date.make(2026, 1, 1)
e.end = e.start.add(1, .hour)
e.cycle = .work
e.until = nil
check(!e.begins(on: .make(2026, 10, 1)) && e.begins(on: .make(2026, 10, 10)), "workday")
e.cycle = .daily
e.interval = 4
check(e.begins(on: .make(2026, 1, 5)) && !e.begins(on: .make(2026, 1, 2)), "shift interval")
check(NotificationPlan.build([e], now: e.start).count == 60, "notification limit")

let december = CalendarWheelModel(date.add(-2), lunar: true)
check(
    december.year == 2026 && december.day == 9 && december.starts[december.month].chinese.month == 11,
    "lunar selection")
let leap = CalendarWheelModel(.make(2025, 7, 25), lunar: true)
check(
    leap.starts.count == 13 && leap.month == 6 && leap.day == 0 && leap.days[0].chinese.isLeapMonth == true,
    "leap month")
check(leap.changing(year: 2026).chinese.month == 6, "map leap month to normal year")
check(
    CalendarWheelModel(.make(2024, 2, 29), lunar: false).changing(year: 2025).key == 20_250_228, "Gregorian leap day")
for date in [
    allowedDates.lowerBound, allowedDates.upperBound.midnight, Date.make(2026, 2, 16), Date.make(2026, 2, 17),
] {
    let wheel = CalendarWheelModel(date, lunar: true)
    check(wheel.days[wheel.day].key == date.key && wheel.days.allSatisfy(allowedDates.contains), "lunar boundary")
}

// Check that the lunar wheel partitions the entire supported civil range,
// including the clipped first and last months and every intervening leap month.
var cursor = allowedDates.lowerBound
var covered = 0
var lunarMonths = 0
while allowedDates.contains(cursor) {
    let wheel = CalendarWheelModel(cursor, lunar: true)
    let first = wheel.days[0]
    let last = wheel.days[wheel.days.count - 1]
    precondition(first.key == cursor.key && wheel.day == 0 && !wheel.days.isEmpty)
    precondition(first.chinese.month == last.chinese.month && first.chinese.isLeapMonth == last.chinese.isLeapMonth)
    for (offset, d) in wheel.days.enumerated() {
        precondition(d.key == cursor.add(offset).key)
        precondition(d.chinese.day == (first.chinese.day ?? 1) + offset)
    }
    let after = last.add(1)
    precondition(after.chinese.day == 1 || !allowedDates.contains(after))
    covered += wheel.days.count
    lunarMonths += 1
    cursor = after
}
check(
    covered == allowedDates.lowerBound.days(to: allowedDates.upperBound) + 1,
    "every day covered once by lunar selector")
print("Lunar wheel coverage: \(lunarMonths) months, \(covered) days")

let scenicDates = (0..<8).map { DayLandscape.forDate(date.add($0)) }
check(Set(scenicDates.map(\.file)).count == 8, "eight distinct offline pictures")
check(DayLandscape.forDate(date) == DayLandscape.forDate(date.at(1439)), "stable until midnight")
check(
    DayLandscape.forDate(.make(2026, 12, 31)) != DayLandscape.forDate(.make(2027, 1, 1)), "New Year changes picture")
check(
    DayLandscape.forDate(allowedDates.lowerBound) != DayLandscape.forDate(allowedDates.lowerBound.add(1)),
    "pre-epoch rotation")
check(DayLandscape.forDate(date.add(8)) == scenicDates[0], "rotation period")
check(
    scenicDates.allSatisfy { FileManager.default.fileExists(atPath: "iOS/Calendar/Scenic" + $0.file + ".jpg") },
    "photo files")

let quiet = FestivalPreferences()
let both = FestivalPreferences(holidays: true, terms: true)
let todayPlan = FestivalPlan.build(both, now: date, planned: [:])
check(FestivalPlan.build(quiet, now: date, planned: [:]).isEmpty, "disabled by default")
check(todayPlan.first?.date == date.at(540) && todayPlan.first?.title == "澳门回归纪念日", "today at 9")
check(todayPlan.first?.request.content.userInfo["festivalDay"] as? Int == date.key, "notice route")
let termsOnly = FestivalPlan.build(.init(terms: true, minute: 475), now: date, planned: [:])
check(termsOnly.first?.date == date.add(2).at(475) && termsOnly.first?.title == "冬至", "terms only")
let late = FestivalPlan.build(both, now: date.at(610), planned: [:])
check(late.first?.date == date.at(610).addingTimeInterval(6), "late opt in")
let history = [late[0].id: late[0].date]
check(
    FestivalPlan.build(both, now: date.at(610).addingTimeInterval(3), planned: history)[0].date == late[0].date,
    "reuse fire date")
check(FestivalPlan.build(both, now: date.at(625), planned: history)[0].date.key == date.add(2).key, "no duplicate")
check(
    FestivalPlan.build(both, now: date.add(1).addingTimeInterval(-2), planned: [:])[0].date.key == date.add(2).key,
    "no next-day catchup")
let doubleDay = Date.make(2026, 6, 21)
let simultaneous = FestivalPlan.build(both, now: doubleDay, planned: [:])
check(simultaneous.first?.title == "夏至、父亲节" && simultaneous[1].date.key != doubleDay.key, "one notice per day")
check(FestivalPlan.build(.init(holidays: true), now: doubleDay, planned: [:])[0].title == "父亲节", "holidays only")
check(FestivalPlan.build(both, now: .make(2026, 4, 5), planned: [:])[0].title == "清明节", "qingming")
check(
    FestivalPlan.build(both, now: .make(2020, 10, 1), planned: [:])[0].title == "中秋、国庆节", "solar and lunar collision")
let many = NotificationPlan.build([e], now: date)
let queue = ReminderQueue.requests(many, todayPlan, snoozes: 6)
check(queue.count == 58 && queue.contains(where: { $0.identifier == todayPlan[0].id }), "combined queue budget")
check(ReminderQueue.requests(many, [], snoozes: 0).count == 60, "all personal")
let sameTime = NotificationPlan(date: todayPlan[0].date, entry: e, body: "测试")
check(
    ReminderQueue.requests([sameTime], todayPlan, snoozes: 63).first?.identifier == sameTime.request.identifier,
    "personal tie priority")

let invalid = Data(
    "BEGIN:VCALENDAR\nBEGIN:VEVENT\nDTSTART;VALUE=DATE:20260230\nSUMMARY:『元旦』\nEND:VEVENT\nEND:VCALENDAR".utf8)
check(FestivalFeed.records(invalid).isEmpty, "bad civil date")
let solar = Almanac.crossings(2026).map { FestivalFeed.Record(key: 20_260_000 + $0.key, name: $0.value) }
check(FestivalFeed.terms(solar, year: 2026)?.count == 24, "full terms")
check(FestivalFeed.terms(Array(solar.dropFirst()), year: 2026) == nil, "reject missing solar term")
check(FestivalFeed.terms(solar, year: 2027) == nil, "wrong year")
let days =
    (try JSONDecoder().decode(
        [Almanac.Off].self, from: Data(contentsOf: URL(fileURLWithPath: "iOS/Resources/DaysOff.json")))).first(
        where: { $0.year == 2026 })!
let rows: [[String: Any]] = (days.freeday + days.workday).map { n in
    let d = Date.make(2026, 1, 1).add(n - 1)
    return ["date": String(format: "%04d-%02d-%02d", d.y, d.m, d.d), "isOffDay": days.freeday.contains(n)]
}
func feed(_ records: [[String: Any]]) throws -> Data {
    try JSONSerialization.data(withJSONObject: ["year": 2026, "papers": ["https://www.gov.cn/"], "days": records])
}
let payload = try feed(rows)
check(FestivalFeed.schedule(payload, year: 2026)?[20_261_010] == "班", "annual workdays")
let duplicate = try feed(rows + [rows[0]])
check(
    FestivalFeed.schedule(duplicate, year: 2026) == nil && FestivalFeed.schedule(payload, year: 2027) == nil,
    "duplicate or wrong schedule")
let partial = try feed(Array(rows.prefix(22)))
check(FestivalFeed.schedule(partial, year: 2026) == nil, "truncated year")
let temp = URL(fileURLWithPath: ".build/Model/synthetic.json")
let archive = FestivalArchive(
    years: [2026: .init(schedule: payload, terms: solar)], checked: date, updated: ["2026休班"])
try JSONEncoder().encode(archive).write(to: temp, options: .atomic)
let restored = FestivalArchive.load(temp)
check(
    restored.years == archive.years && !restored.needsUpdate(date.at(600)) && restored.needsUpdate(date.add(1)),
    "cache roundtrip and throttle")
try Data("bad".utf8).write(to: temp, options: .atomic)
check(FestivalArchive.load(temp).years.isEmpty, "bad cache fallback")
let custom = Almanac()
custom.install(year: 2026, daysOff: [date.key: "班"], solar: nil, festivals: [date.key: ["全国交通安全日"]])
check(custom.info(date).flag == "班" && custom.info(date).holiday.contains("、"), "merge")
restored.install(into: custom)
check(custom.info(date).flag.isEmpty && custom.info(.make(2026, 10, 10)).flag == "班", "replace and invalidate")
check(DateIcon.name(on: date) == "DateW0D20", "Sunday icon")
check(DateIcon.name(on: .make(2024, 2, 29)) == "DateW4D29", "leap day icon")
check(DateIcon.name(on: .make(2026, 12, 31).add(1)) == "DateW5D1", "year boundary icon")
check(DateIcon.alternate(on: date, primary: "DateW0D20") == nil, "restore packaged primary icon")
check(DateIcon.alternate(on: date, primary: "AppIcon") == "DateW0D20", "select alternate")
let iconNames = Set((0..<3653).map { DateIcon.name(on: date.add($0)) })
check(iconNames.count == 217, "all weekday and date pairs")
print("Passed \(checks) assertions")
