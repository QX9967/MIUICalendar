import EventKit
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

extension Color {
    static let mi = Color(red: 0.225, green: 0.50, blue: 0.992)
    static let secondaryText = Color(
        uiColor: UIColor { UIColor(white: $0.userInterfaceStyle == .dark ? 0.72 : 0.40, alpha: 1) })
    static let paper = Color(uiColor: .systemBackground)
    static let panel = Color(
        uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 0.14, alpha: 1) : .white })
    static let canvas = Color(
        uiColor: UIColor {
            $0.userInterfaceStyle == .dark ? UIColor(white: 0.055, alpha: 1) : UIColor(white: 0.965, alpha: 1)
        })
    static let colors: [Color] = [.mi, .pink, .orange, .purple, .teal, .green, .red]
}
extension Entry { var tint: Color { Color.colors[color % Color.colors.count] } }
extension View {
    func card(_ pad: CGFloat = 16) -> some View {
        self.padding(.horizontal, pad).frame(maxWidth: .infinity, alignment: .leading).background(
            Color.panel, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
    func errorAlert(_ error: Binding<String?>) -> some View {
        alert(
            "日历",
            isPresented: Binding(get: { error.wrappedValue != nil }, set: { if !$0 { error.wrappedValue = nil } })
        ) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(error.wrappedValue ?? "")
        }
    }
}
enum Screen: Identifiable {
    case create(Entry)
    case detail(Occurrence)
    case settings
    case day(Date)
    case system(Entry)
    case file(URL)
    var id: String { String(describing: self) }
}
final class Delegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let snooze = UNNotificationAction(identifier: "later", title: "10 分钟后提醒")
        center.setNotificationCategories([.init(identifier: "calendar", actions: [snooze], intentIdentifiers: [])])
        return true
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions
    {
        if notification.request.content.userInfo["festivalDay"] != nil {
            await MainActor.run { Store.shared.schedule() }
        }
        return [.banner, .list, .sound]
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async
    {
        let content = response.notification.request.content
        if response.actionIdentifier == "later" {
            try? await center.add(
                UNNotificationRequest(
                    identifier: "later-" + UUID().uuidString, content: content,
                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: false)))
        } else if let key = content.userInfo["festivalDay"] as? Int,
            let day = FestivalFeed.civil(key, year: key / 10000)
        {
            await MainActor.run { Store.shared.festivalDay = day }
        } else if let id = content.userInfo["item"] as? String {
            await MainActor.run { Store.shared.noticeID = UUID(uuidString: id) }
        }
    }
}
@main struct CalendarApp: App {
    @UIApplicationDelegateAdaptor(Delegate.self) var delegate
    @StateObject private var store = Store.shared
    @AppStorage("theme") var theme = 0
    var body: some Scene {
        WindowGroup {
            Home().environmentObject(store).environment(\.locale, cn).environment(\.calendar, greg)
                .preferredColorScheme(theme == 0 ? nil : theme == 1 ? .light : .dark).tint(.mi)
        }
    }
}

enum ToolPage: String, Identifiable {
    case search, calc
    var id: String { rawValue }
}

struct Home: View {
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) var phase
    @Environment(\.accessibilityReduceMotion) var reduced
    @AppStorage("first") var first = 1
    @State var level = UserDefaults.standard.object(forKey: "level") as? Int ?? 1
    @State var screen: Screen?
    @State var menu = false
    @State private var tool: ToolPage?
    @State private var choosingDate = false
    @AppStorage("photoDay") var photoDay = true
    var scenic: Bool { tab == 3 && photoDay }
    @State var today = Date().midnight
    @State var forward = true
    @Namespace var nav
    private let names = ["年", "月", "周", "日"]
    var date: Date { store.selection }
    var tab: Int { store.tab }
    var motion: Animation? { reduced ? nil : .smooth(duration: 0.27) }
    func show(_ e: Occurrence) { screen = e.entry.systemID == nil ? .detail(e) : .system(e.entry) }
    func move(_ amount: Int) {
        forward = amount > 0
        let unit: [Calendar.Component] = [.year, level == 0 ? .weekOfYear : .month, .weekOfYear, .day]
        let destination = date.add(amount, unit[tab]).clipped.midnight
        guard destination != date else { return }
        withAnimation(motion) {
            store.selection = destination
        }
    }
    func pick(_ d: Date) {
        withAnimation(motion) {
            if tab == 0 { store.tab = 1 } else if tab == 1 && d.key == date.key { level = level == 0 ? 1 : 0 }
            store.selection = d.clipped.midnight
        }
    }
    func create(_ day: Date, hour: Int? = nil) {
        var e = Entry(day: day, hour: hour)
        e.reminder = UserDefaults.standard.object(forKey: "defaultReminder") as? Int ?? 10
        screen = .create(e)
    }
    func pageID() -> Int {
        switch tab {
        case 0: return date.y
        case 1: return 0
        case 2: return date.week(first).key
        default: return date.key
        }
    }
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topTrailing) {
                Color.canvas.ignoresSafeArea()
                VStack(spacing: 0) {
                    header
                    ZStack {
                        Group {
                            switch tab {
                            case 0: YearGrid(date: date, first: first, pick: pick)
                            case 1:
                                MonthPage(
                                    date: date, today: today, first: first, level: $level,
                                    navigate: { store.selection = $0 }, pick: pick, open: show,
                                    details: { screen = .day($0) }, create: { create($0) })
                            case 3 where photoDay:
                                ScenicDay(
                                    date: date, pick: pick, open: show, details: { screen = .day($0) },
                                    choose: { choosingDate = true }, create: { create($0) })
                            default:
                                HoursPage(
                                    date: date, week: tab == 2, first: first, pick: pick, open: show,
                                    create: { create($0, hour: $1) })
                            }
                        }.id("\(tab)-\(pageID())").transition(
                            .asymmetric(
                                insertion: .move(edge: forward ? .trailing : .leading),
                                removal: .move(edge: forward ? .leading : .trailing)))
                    }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped().contentShape(Rectangle())
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 22).onEnded { v in
                                guard tab != 1 else { return }
                                let t = v.translation
                                if abs(t.width) > max(45, abs(t.height) * 1.35) { move(t.width < 0 ? 1 : -1) }
                            }, including: tab == 1 ? .subviews : .all)
                }
                .overlay(alignment: .bottom) {
                    VStack(spacing: 26) {
                        if date != today {
                            Button {
                                withAnimation(motion) { store.selection = today }
                            } label: {
                                Text("今").font(.system(size: 19, weight: .bold)).foregroundStyle(.white)
                                    .frame(width: 78, height: 44).background(Color.mi.opacity(0.94), in: Capsule())
                                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 1.5))
                                    .shadow(color: Color.mi.opacity(0.31), radius: 8, y: 7)
                            }.buttonStyle(.plain).accessibilityLabel("回到今天").accessibilityIdentifier("today")
                                .transition(.scale(scale: 0.76).combined(with: .opacity))
                        }
                        bottom
                    }.padding(.bottom, geo.safeAreaInsets.bottom > 0 ? 0 : 8)
                }
                .accessibilityHidden(menu || choosingDate)
                if menu {
                    Color.black.opacity(0.002).ignoresSafeArea().onTapGesture {
                        withAnimation(motion) { menu = false }
                    }
                    VStack(spacing: 0) {
                        menuRow("搜索日程", "magnifyingglass") { tool = .search }
                        menuRow("日期跳转", "chevron.right.2") { choosingDate = true }
                        menuRow("日期推算", "clock") { tool = .calc }
                        if tab == 3 {
                            menuRow(photoDay ? "切换到时间轴" : "切换到图像台历", photoDay ? "clock" : "photo") {
                                photoDay.toggle()
                            }
                        }
                        menuRow("设置", "gearshape") { screen = .settings }
                    }.padding(8).frame(width: 198).background(Color.panel, in: RoundedRectangle(cornerRadius: 24))
                        .shadow(color: .black.opacity(0.12), radius: 16, y: 5).padding(.trailing, 12)
                        .transition(.scale(scale: 0.78, anchor: .topTrailing).combined(with: .opacity))
                }
            }
        }
        .dateDialog(isPresented: $choosingDate, date: date) { chosen in
            store.selection = chosen
            store.tab = 1
        }
        .fullScreenCover(item: $tool) { page in
            switch page {
            case .search: SearchView()
            case .calc: Calculator(date: date)
            }
        }
        .sensoryFeedback(.selection, trigger: level)
        .sensoryFeedback(.selection, trigger: store.selection)
        .sensoryFeedback(.selection, trigger: tab)
        .onChange(of: level) { _, v in UserDefaults.standard.set(v, forKey: "level") }
        .onChange(of: tab) { _, v in UserDefaults.standard.set(v, forKey: "lastTab") }
        .onChange(of: date.first) { store.refresh() }
        .onChange(of: phase, initial: true) { _, p in
            if p == .active {
                checkDay()
                store.refresh()
                store.schedule()
                store.updateFestivals()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            checkDay()
            store.schedule()
            store.updateFestivals()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            checkDay()
            store.schedule()
        }
        .onChange(of: store.festivalDay, initial: true) { _, day in
            guard let day else { return }
            menu = false
            choosingDate = false
            tool = nil
            screen = nil
            store.tab = 1
            store.selection = day
            store.festivalDay = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in store.refresh() }
        .onChange(of: store.noticeID, initial: true) { _, id in
            if let e = store.entries.first(where: { $0.id == id }) {
                show(e.instance(on: Date()) ?? e.occurrence(e.start))
                store.noticeID = nil
            }
        }
        .onOpenURL { url in
            if url.isFileURL {
                screen = .file(url)
            } else if url.scheme == "miuical", let n = Int(url.lastPathComponent),
                (19_010_101...21_001_231).contains(n)
            {
                store.selection = Date.make(n / 10000, n / 100 % 100, n % 100)
                store.tab = 1
            }
        }
        .sheet(item: $screen, onDismiss: { store.refresh() }) { s in
            Group {
                switch s {
                case .create(let e): Editor(item: e)
                case .detail(let o): EventDetail(event: o)
                case .system(let item): SystemEditor(store: store, item: item)
                case .day(let d): DayDetails(date: d)
                case .file(let url): ImportView(url: url)
                case .settings: SettingsView()
                }
            }.presentationCornerRadius(32).presentationDragIndicator(.visible)
        }
        .errorAlert($store.warning)
    }
    func checkDay() {
        IconSync.shared.refresh()
        let now = Date().midnight
        if date == today { store.selection = now }
        today = now
    }
    func menuRow(_ title: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(motion) {
                menu = false
                action()
            }
        } label: {
            HStack(spacing: 11) {
                Image(systemName: icon).frame(width: 21)
                Text(title).font(.system(size: 16, weight: .medium))

                Spacer()
            }
            .frame(height: 44).padding(.horizontal, 12).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    var header: some View {
        HStack(spacing: 6) {
            if !scenic {
                Button {
                    withAnimation(motion) { choosingDate = true }
                } label: {
                    HStack(spacing: 2) {
                        Text(
                            tab == 0
                                ? String(date.y) : date.y != today.y ? "\(String(date.y))/\(date.m)" : "\(date.m)月"
                        ).font(.system(size: 31, weight: .bold))
                        if tab == 0 {
                            VStack(alignment: .leading, spacing: 2) {
                                Label(Almanac.year(date.y - 1984), systemImage: "minus").foregroundStyle(.red)
                                Label("农历初一", systemImage: "minus").foregroundStyle(Color.mi)
                            }.font(.system(size: 10))
                        } else if date != today {
                            let delta = today.days(to: date)
                            Text(String(abs(delta)) + "天" + (delta < 0 ? "前" : "后"))
                                .font(.system(size: 13)).offset(y: 7)
                        }
                    }.lineLimit(1).minimumScaleFactor(0.65)
                }.accessibilityIdentifier("jumpTitle")
            }
            Spacer()
            Button {
                create(date)
            } label: {
                Image(systemName: "plus").frame(width: 44, height: 48)
            }.accessibilityLabel("新建").accessibilityIdentifier("add")
            Button {
                withAnimation(motion) { menu.toggle() }
            } label: {
                Image(systemName: "ellipsis").rotationEffect(.degrees(90)).frame(width: 44, height: 48)
            }.accessibilityLabel("更多").accessibilityIdentifier("more")
        }.font(.system(size: 22, weight: .regular)).buttonStyle(.plain).padding(.leading, 24).padding(.trailing, 11)
            .frame(height: 54)
            .background((scenic ? Color.canvas : Color.paper).ignoresSafeArea(edges: .top))
    }
    var bottom: some View {
        HStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { i in
                Button {
                    forward = i > tab
                    withAnimation(motion) { store.tab = i }
                } label: {
                    VStack(spacing: 3) {
                        MiniIcon(index: i, day: today.d)
                        Text(names[i]).font(.system(size: 11, weight: .medium))
                    }.frame(maxWidth: .infinity).frame(height: 48).contentShape(Capsule()).background {
                        if tab == i {
                            Capsule().fill(Color.primary.opacity(0.07)).matchedGeometryEffect(
                                id: "selection", in: nav)
                        }
                    }
                }.accessibilityLabel(names[i] + "视图").accessibilityIdentifier("tab\(i)").accessibilityAddTraits(
                    tab == i ? .isSelected : [])
            }
        }.buttonStyle(.plain).padding(4).background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.5), lineWidth: 1)).shadow(
                color: .black.opacity(0.09), radius: 20, y: 6
            ).padding(.horizontal, 24)
    }
}
struct MiniIcon: View {
    let index: Int, day: Int
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3).stroke(lineWidth: 2.3)
            if index == 3 {
                Text(String(day)).font(.system(size: 10, weight: .bold))
            } else if index == 0 {
                VStack(spacing: 1.6) {
                    ForEach(0..<3, id: \.self) { _ in
                        HStack(spacing: 2) {
                            ForEach(0..<3, id: \.self) { _ in Circle().frame(width: 2.2, height: 2.2) }
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Capsule().frame(width: 11, height: 2)
                    if index == 1 { Capsule().frame(width: 7, height: 2) }
                }.offset(y: index == 2 ? -2 : 0)
            }
        }.frame(width: 18, height: 16).frame(height: 21)
    }
}
