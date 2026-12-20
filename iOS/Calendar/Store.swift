import EventKit
import EventKitUI
import SwiftUI
import UserNotifications

@MainActor final class Store: ObservableObject {
    static let shared = Store()
    private(set) var calendarRevision = 0
    private var byDay = [Date: [Occurrence]]()
    @Published private(set) var entries = [Entry]() {
        didSet {
            calendarRevision &+= 1
            byDay.removeAll(keepingCapacity: true)
        }
    }
    @Published private(set) var system = [Entry]() {
        didSet {
            calendarRevision &+= 1
            byDay.removeAll(keepingCapacity: true)
        }
    }
    @Published var warning: String?
    @Published var selection = Date().midnight
    @Published var tab = UserDefaults.standard.integer(forKey: "lastTab")
    @Published var showSystem = UserDefaults.standard.bool(forKey: "showSystem")
    @Published var calendars = [EKCalendar]()
    @Published var hidden = Set(UserDefaults.standard.stringArray(forKey: "hidden") ?? [])
    @Published var noticeID: UUID?
    @Published var festivalDay: Date?
    @Published private(set) var archive = FestivalArchive()
    @Published private(set) var syncing = false
    @Published private(set) var syncError: String?
    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined
    @Published private(set) var nextFestival: FestivalPlan?
    @Published private(set) var reminderError: String?
    @Published var preferences = FestivalPreferences() {
        didSet {
            guard preferences != oldValue else { return }
            defaults.set(try? JSONEncoder().encode(preferences), forKey: "festivalPreferences")
            if preferences.enabled && !oldValue.enabled {
                Task {
                    let center = UNUserNotificationCenter.current()
                    if await center.notificationSettings().authorizationStatus == .notDetermined {
                        do { _ = try await center.requestAuthorization(options: [.alert, .sound, .badge]) } catch {
                            reminderError = error.localizedDescription
                        }
                    }
                    schedule()
                }
            } else {
                schedule()
            }
        }
    }
    private var archiveURL: URL { url.deletingPathExtension().appendingPathExtension("festivals.json") }
    private var defaults: UserDefaults {
        if url.lastPathComponent.hasPrefix("QA-") { return UserDefaults(suiteName: url.lastPathComponent)! }
        return .standard
    }
    let ek = EKEventStore()
    private var valid = true
    private var reminders: Task<Void, Never>?
    private var lookup: Task<Void, Never>?
    private let url: URL = {
        #if DEBUG && targetEnvironment(simulator)
            if let id = ProcessInfo.processInfo.environment["CALENDAR_UI_SESSION"], let session = UUID(uuidString: id)
            {
                return URL.applicationSupportDirectory.appending(path: "QA-" + session.uuidString + ".json")
            }
        #endif
        return URL.applicationSupportDirectory.appending(path: "events.json")
    }()
    var all: [Entry] { entries + system }
    init() {
        archive = FestivalArchive.load(archiveURL)
        archive.install()
        if let raw = defaults.data(forKey: "festivalPreferences"),
            let value = try? JSONDecoder().decode(FestivalPreferences.self, from: raw)
        {
            preferences = value
        }
        if UserDefaults.standard.object(forKey: "lastTab") == nil { tab = 1 }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: url.path) {
                entries = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: url))
            }
        } catch {
            valid = false
            warning = "本地日程读取失败，已保护原文件。" + error.localizedDescription
        }
    }
    func list(_ day: Date) -> [Occurrence] {
        let key = day.midnight
        if let cached = byDay[key] { return cached }
        if byDay.count > 250 { byDay.removeAll(keepingCapacity: true) }
        let items = all.compactMap { $0.instance(on: day) }.sorted {
            ($0.entry.allDay ? 0 : 1, $0.begin) < ($1.entry.allDay ? 0 : 1, $1.begin)
        }
        byDay[key] = items
        return items
    }
    @discardableResult func persist(_ items: [Entry]) -> Bool {
        guard valid else {
            warning = "本地文件读取异常，无法覆盖保存"
            return false
        }
        do {
            try JSONEncoder().encode(items).write(
                to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            entries = items
            schedule()
            return true
        } catch {
            warning = error.localizedDescription
            return false
        }
    }
    func save(_ entry: Entry) -> Bool {
        var copy = entries
        if let i = copy.firstIndex(where: { $0.id == entry.id }) { copy[i] = entry } else { copy.append(entry) }
        return persist(copy)
    }
    func erase(_ e: Entry, only: Date? = nil) -> Bool {
        if let only {
            var item = e
            item.excludes.append(only.key)
            return save(item)
        }
        return persist(entries.filter { $0.id != e.id })
    }
    func refresh() {
        lookup?.cancel()
        guard showSystem, EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            if showSystem {
                showSystem = false
                UserDefaults.standard.set(false, forKey: "showSystem")
            }
            system = []
            calendars = []
            return
        }
        calendars = ek.calendars(for: .event)
        let cal = calendars.filter { !hidden.contains($0.calendarIdentifier) }
        guard !cal.isEmpty else {
            system = []
            return
        }
        let month = selection.first
        lookup = Task {
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }
            let p = ek.predicateForEvents(withStart: month.add(-2, .month), end: month.add(3, .month), calendars: cal)
            let values = ek.events(matching: p)
            system = values.compactMap { event in
                guard let start = event.startDate, let end = event.endDate, let id = event.eventIdentifier else {
                    return nil
                }
                var e = Entry(day: start)
                e.start = start
                e.end = event.isAllDay ? end.addingTimeInterval(-1) : end
                e.allDay = event.isAllDay
                e.title = event.title ?? "无标题"
                e.systemID = id
                e.note = event.notes ?? ""
                e.place = event.location ?? ""
                e.color = 4
                e.reminder = -1
                return e
            }
        }
    }
    func connect(_ on: Bool) async throws {
        if on {
            guard try await ek.requestFullAccessToEvents() else { throw CalendarFailure("未获得日历权限，请在系统设置中允许完全访问。") }
        }
        showSystem = on
        UserDefaults.standard.set(on, forKey: "showSystem")
        refresh()
    }
    func updateFestivals(manual: Bool = false) {
        let now = Date()
        guard !syncing, manual || (archive.needsUpdate(now) && !url.lastPathComponent.hasPrefix("QA-")) else {
            return
        }
        syncing = true
        syncError = nil
        Task {
            defer { syncing = false }
            do {
                let result = try await archive.sync(now: now, url: archiveURL)
                let changed = archive.years != result.years
                if changed {
                    result.install()
                    calendarRevision &+= 1
                    byDay.removeAll()
                }
                archive = result
                if changed { schedule() }
            } catch { syncError = "缓存写入失败，已保留原数据" }
        }
    }

    func schedule(ask: Bool = false) {
        reminders?.cancel()
        let items = entries.filter { $0.reminder >= 0 || $0.timer || $0.alarm }
        reminders = Task {
            let center = UNUserNotificationCenter.current()
            if ask && !items.isEmpty {
                do {
                    let ok = try await center.requestAuthorization(options: [.sound, .alert, .badge])
                    if !ok { warning = "日程已保存。通知权限未开启，请在系统设置中允许通知。" }
                } catch { warning = error.localizedDescription }
            }
            let status = await center.notificationSettings().authorizationStatus
            guard !Task.isCancelled else { return }
            authorization = status
            let authorized = status == .authorized || status == .provisional
            let prefs = preferences
            let now = Date()
            let prior = defaults.dictionary(forKey: "plannedFestivals") as? [String: Date] ?? [:]
            let (personal, festival) = await Task.detached(priority: .utility) {
                guard authorized else { return ([NotificationPlan](), [FestivalPlan]()) }
                return (NotificationPlan.build(items, now: now), FestivalPlan.build(prefs, now: now, planned: prior))
            }.value
            guard !Task.isCancelled else { return }
            let pending = await center.pendingNotificationRequests()
            guard !Task.isCancelled else { return }
            let ids = Set(items.map { $0.id.uuidString })
            let snoozes = pending.filter {
                $0.identifier.hasPrefix("later-") && ids.contains($0.content.userInfo["item"] as? String ?? "")
            }
            let requests = ReminderQueue.requests(personal, festival, snoozes: snoozes.count)
            let keep = Set((requests + snoozes).map(\.identifier))
            center.removePendingNotificationRequests(
                withIdentifiers: pending.map(\.identifier).filter { !keep.contains($0) })
            var scheduled = prior.filter { $0.key == "festival-\(now.key)" && $0.value <= now }
            let dates = Dictionary(uniqueKeysWithValues: festival.map { ($0.id, $0.date) })
            reminderError = nil
            for request in requests {
                guard !Task.isCancelled else { return }
                let id = request.identifier
                do {
                    if let day = dates[id], prior[id] == day,
                        pending.contains(where: {
                            $0.identifier == id && $0.content.title == request.content.title
                                && $0.content.body == request.content.body
                        })
                    {
                        scheduled[id] = day
                        continue
                    }
                    try await center.add(request)
                    if let day = dates[id] {
                        scheduled[id] = day
                    }
                } catch {
                    if dates[id] != nil {
                        reminderError = error.localizedDescription
                    } else {
                        warning = error.localizedDescription
                    }
                }
            }
            guard !Task.isCancelled else { return }
            defaults.set(scheduled, forKey: "plannedFestivals")
            nextFestival = festival.first { scheduled[$0.id] != nil && $0.date > Date() }

        }
    }
}
struct SystemEditor: UIViewControllerRepresentable {
    let store: Store
    var item: Entry
    var completion: ((Bool) -> Void)? = nil
    @Environment(\.dismiss) var dismiss
    class Coordinator: NSObject, EKEventEditViewDelegate {
        var owner: SystemEditor
        init(_ value: SystemEditor) { owner = value }
        func eventEditViewController(
            _ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction
        ) {
            Task { @MainActor in
                self.owner.store.refresh()
                self.owner.dismiss()
                self.owner.completion?(action == .saved)
            }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let vc = EKEventEditViewController()
        vc.eventStore = store.ek
        vc.editViewDelegate = context.coordinator
        if let id = item.systemID {
            let predicate = store.ek.predicateForEvents(
                withStart: item.start.addingTimeInterval(-1), end: item.end.addingTimeInterval(1), calendars: nil)
            if let exact = store.ek.events(matching: predicate).first(where: {
                $0.eventIdentifier == id && $0.startDate == item.start
            }) {
                vc.event = exact
            } else {
                Task { @MainActor in
                    dismiss()
                    store.warning = "该系统日程已更改，请刷新后重试。"
                }
            }
        } else {
            let e = EKEvent(eventStore: store.ek)
            e.title = item.title
            e.location = item.place
            e.notes = item.note
            e.startDate = item.start
            e.endDate = item.allDay ? item.end.midnight.add(1) : item.end
            e.isAllDay = item.allDay
            var offsets = Set<Int>()
            if item.reminder >= 0 {
                offsets.insert(item.allDay ? item.minute : -item.reminder)
                if item.allDay && item.advance { offsets.insert(item.minute - 4320) }
            }
            if item.alarm { offsets.insert(item.allDay ? item.minute : 0) }
            if item.timer && !item.allDay { offsets.insert(-5) }
            for n in offsets { e.addAlarm(EKAlarm(relativeOffset: TimeInterval(n * 60))) }
            if let f = [
                Cycle.daily: EKRecurrenceFrequency.daily, .weekly: .weekly, .monthly: .monthly, .yearly: .yearly,
            ][item.cycle] {
                e.addRecurrenceRule(
                    EKRecurrenceRule(
                        recurrenceWith: f, interval: item.interval, end: item.until.map { EKRecurrenceEnd(end: $0) }))
            }
            vc.event = e
        }
        return vc
    }
    func updateUIViewController(_ vc: EKEventEditViewController, context: Context) {}
}
