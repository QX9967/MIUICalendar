import Foundation

/// Each column identifies an actual civil day. A leap month has its own start, even
/// though its month number is the same as that of the preceding month.
struct CalendarWheelModel {
    let lunar: Bool
    let year: Int
    let starts: [Date]
    let month: Int
    let days: [Date]
    let day: Int
    var years: ClosedRange<Int> { (lunar ? 1900 : 1901)...2100 }
    private static func months(in year: Int, lunar: Bool) -> [Date] {
        if !lunar { return (1...12).map { Date.make(year, $0, 1) } }
        let calendar = Calendar(identifier: .chinese)
        let interval = calendar.dateInterval(of: .year, for: Date.make(year, 6, 1))!
        var cursor = interval.start.midnight
        var values = [Date]()
        while cursor < interval.end && values.count < 13 {
            let next = cursor.add(length(of: cursor, lunar: true)).midnight
            if next > allowedDates.lowerBound && cursor <= allowedDates.upperBound { values.append(cursor) }
            cursor = next
        }
        return values
    }
    init(_ selected: Date, lunar: Bool) {
        let date = selected.clipped.midnight
        self.lunar = lunar
        let year = lunar ? Calendar(identifier: .chinese).dateInterval(of: .year, for: date.at(720))!.start.y : date.y
        self.year = year
        let months = Self.months(in: year, lunar: lunar)
        starts = months
        let index = months.lastIndex { $0 <= date } ?? 0
        month = index
        let start = months[index]
        let length = Self.length(of: start, lunar: lunar)
        let valid = (0..<length).map { start.add($0) }.filter(allowedDates.contains)
        days = valid
        day = valid.firstIndex { $0.key == date.key } ?? 0
    }
    private static func length(of date: Date, lunar: Bool) -> Int {
        // Derive the length from the following new moon. Calendar.range can be empty.
        if lunar { return date.add(29).chinese.day == 1 ? 29 : 30 }
        return greg.range(of: .day, in: .month, for: date.at(720))!.count
    }
    func changing(month start: Date) -> Date {
        let ordinal = starts[month].days(to: days[day])
        return start.add(min(ordinal, Self.length(of: start, lunar: lunar) - 1)).clipped.midnight
    }
    func changing(year target: Int) -> Date {
        guard years.contains(target) else { return days[day] }
        let options = Self.months(in: target, lunar: lunar)
        if !lunar { return changing(month: options[month]) }
        let old = starts[month].chinese
        let same = options.filter { $0.chinese.month == old.month }
        let chosen =
            same.first { $0.chinese.isLeapMonth == old.isLeapMonth } ?? same.first
            ?? (target == years.lowerBound ? options[0] : options[options.count - 1])
        return changing(month: chosen)
    }
}
