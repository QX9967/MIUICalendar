import AppIntents
import Foundation

enum ShortcutKind: String, AppEnum {
    case normal, birthday, anniversary, countdown
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "日历类型"
    static let caseDisplayRepresentations: [ShortcutKind: DisplayRepresentation] = [
        .normal: "日程", .birthday: "生日", .anniversary: "纪念日", .countdown: "倒数日",
    ]
    var kind: Kind {
        switch self {
        case .normal: return .normal

        case .birthday: return .birthday

        case .anniversary: return .anniversary

        case .countdown: return .countdown
        }
    }
}
struct AddCalendarItem: AppIntent {
    static let title: LocalizedStringResource = "创建日历事项"
    static let openAppWhenRun = true
    @Parameter(title: "类型", default: .normal) var category: ShortcutKind
    @Parameter(title: "标题或姓名") var name: String
    @Parameter(title: "日期和时间") var date: Date
    @Parameter(title: "时长（分钟）", default: 60, inclusiveRange: (1, 1440)) var duration: Int
    @Parameter(title: "地点") var place: String?
    @Parameter(title: "备注") var notes: String?
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard allowedDates.contains(date) else { throw CalendarFailure("日期超出范围") }
        var e = Entry(day: date)
        e.setKind(category.kind)
        e.title = name
        e.start = e.allDay ? date.midnight : date

        e.end = e.allDay ? e.start : date.add(duration, .minute)
        e.place = place ?? ""
        e.note = notes ?? ""
        e.reminder = -1
        if let message = e.validation { throw CalendarFailure(message) }
        guard Store.shared.save(e) else { throw CalendarFailure("无法保存") }
        Store.shared.selection = date.midnight
        Store.shared.tab = 1
        return .result(value: e.id.uuidString)
    }
}
struct GetCalendarItems: AppIntent {
    static let title: LocalizedStringResource = "查询本地日程"
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    @Parameter(title: "日期") var date: Date
    @Parameter(title: "关键词") var keyword: String?
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[String]> {
        let results = Store.shared.entries.compactMap { $0.instance(on: date) }.filter {
            keyword == nil || $0.entry.label.localizedCaseInsensitiveContains(keyword ?? "")
        }
        return .result(
            value: results.sorted { $0.begin < $1.begin }.map {
                "\($0.entry.label) · \($0.period) · \($0.entry.id.uuidString)"
            })
    }
}
struct ChangeCalendarItem: AppIntent {
    static let title: LocalizedStringResource = "更新本地日程"
    static let openAppWhenRun = true
    @Parameter(title: "事项 UUID") var identifier: String
    @Parameter(title: "新标题") var name: String
    @Parameter(title: "新日期") var date: Date?
    @MainActor func perform() async throws -> some IntentResult {
        guard var e = Store.shared.entries.first(where: { !$0.external && $0.id == UUID(uuidString: identifier) })
        else { throw CalendarFailure("未找到本地日程") }
        e.title = name
        if let date {
            guard allowedDates.contains(date) else { throw CalendarFailure("日期超出范围") }
            let newStart = e.allDay ? date.midnight : date
            e.end = e.end.addingTimeInterval(newStart.timeIntervalSince(e.start))
            e.start = newStart
        }
        if let message = e.validation { throw CalendarFailure(message) }
        if #available(iOS 18.0, *) {
            try await requestConfirmation(dialog: "确认更新为 \(e.label)？")
        } else {
            try await requestConfirmation()
        }
        guard Store.shared.save(e) else { throw CalendarFailure("无法保存") }
        return .result()
    }
}
struct RemoveCalendarItem: AppIntent {
    static let title: LocalizedStringResource = "删除本地日程"
    static let openAppWhenRun = true
    @Parameter(title: "事项 UUID") var identifier: String
    @MainActor func perform() async throws -> some IntentResult {
        guard let e = Store.shared.entries.first(where: { !$0.external && $0.id == UUID(uuidString: identifier) })
        else { throw CalendarFailure("未找到本地日程") }
        if #available(iOS 18.0, *) {
            try await requestConfirmation(dialog: "确认删除 \(e.label) 及其全部重复日程？")
        } else {
            try await requestConfirmation()
        }
        guard Store.shared.erase(e) else { throw CalendarFailure("无法删除") }
        return .result()
    }
}
struct QueryFestival: AppIntent {
    static let title: LocalizedStringResource = "查询当月节日与休班"
    @Parameter(title: "选择月份") var date: Date
    @Parameter(title: "查询放假调休", default: false) var legal: Bool
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[String]> {
        _ = Store.shared
        let from = date.first
        if legal && !Almanac.shared.hasDaysOff(from.y) { throw CalendarFailure("该年暂无放假调休数据") }
        var list = [String]()
        for i in 0..<from.days(to: from.add(1, .month)) {
            let d = from.add(i)
            let info = Almanac.shared.info(d)
            let value = legal ? info.flag : [info.term, info.holiday].filter { !$0.isEmpty }.joined(separator: "、")
            if !value.isEmpty { list.append(d.short + " " + value) }
        }
        return .result(value: list)
    }
}
