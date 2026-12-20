import Foundation

struct DayLandscape: Equatable {
    let file: String, caption: String
    static let collection = [
        DayLandscape(file: "Mountain", caption: "冰湖倒影雪峰寒"),
        DayLandscape(file: "Coast", caption: "落日熔金海鸟归"),
        DayLandscape(file: "Bamboo", caption: "一径竹深听晓风"),
        DayLandscape(file: "Desert", caption: "长风吹过万重沙"),
        DayLandscape(file: "Spring", caption: "樱花照水远山明"),
        DayLandscape(file: "Autumn", caption: "枫林尽染一湖秋"),
        DayLandscape(file: "Meadow", caption: "草色遥连雪岭青"),
        DayLandscape(file: "Aurora", caption: "一湾星夜映流光"),
    ]
    static func forDate(_ date: Date) -> DayLandscape {
        // Civil days, not 24-hour intervals, keep the sequence stable on DST changes.
        let offset = Date.make(2026, 12, 20).days(to: date)
        let count = collection.count
        return collection[(offset % count + count) % count]
    }
}
