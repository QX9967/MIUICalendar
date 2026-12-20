import ContactsUI
import SwiftUI

struct Editor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var item: Entry
    @State private var system = false
    @State var contacts = false
    @State var notify = false
    @State var changed = false
    @State private var error: String?
    @State private var drafts = [Kind: Entry]()
    @State private var destination = false
    let existing: Bool
    let onSaved: () -> Void
    init(item: Entry, existing: Bool = false, onSaved: @escaping () -> Void = {}) {
        _item = State(initialValue: item)
        self.existing = existing
        self.onSaved = onSaved
    }
    var normal: Bool { item.kind == .normal }
    var birthday: Bool { item.kind == .birthday }
    var cycles: [Cycle] {
        normal ? Cycle.allCases : item.kind == .countdown ? [.never, .monthly, .yearly] : [.yearly, .lunar]
    }
    var parsed: (Date, String)? {
        normal && !existing && !changed ? Entry.parsed(item.title, relativeTo: item.start) : nil
    }
    func save() {
        if let (date, title) = parsed {
            item.start = date
            item.end = date.add(1, .hour)
            item.title = title
        }
        item.title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !normal { item.end = item.start }
        if normal && item.allDay && item.end < item.start { item.end = item.start }
        if item.allDay {
            item.start = item.start.midnight
            item.end = item.end.midnight
            item.timer = false
        }
        if let message = item.validation {
            error = message
            return
        }
        if destination {
            system = true
            return
        }
        guard store.save(item) else {
            error = store.warning
            store.warning = nil
            return
        }
        store.selection = item.start.midnight.clipped
        store.schedule(ask: item.reminder >= 0 || item.timer || item.alarm)
        dismiss()
        onSaved()
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel("取消")
                Spacer()
                Text((existing ? "编辑" : "创建") + item.kind.rawValue).font(.system(size: 18, weight: .medium))
                Spacer()
                Button {
                    save()
                } label: {
                    Image(systemName: "checkmark").frame(width: 44, height: 44)
                }.accessibilityLabel("保存").accessibilityIdentifier("save")
            }.font(.system(size: 21)).buttonStyle(.plain).padding(.vertical, 9).padding(.horizontal, 10)
            if !existing {
                HStack(spacing: 10) {
                    ForEach(Kind.allCases, id: \.self) { k in
                        Button {
                            guard k != item.kind else { return }
                            drafts[item.kind] = item
                            var next = Entry(day: item.start)
                            next.setKind(k)
                            withAnimation(.easeInOut(duration: 0.18)) {
                                item = drafts[k] ?? next
                                destination = false
                            }
                        } label: {
                            Text(k.rawValue).font(.system(size: 14, weight: k == item.kind ? .semibold : .regular))
                                .frame(maxWidth: .infinity).frame(height: 40)
                                .foregroundStyle(k == item.kind ? .white : Color.secondary).background(
                                    k == item.kind ? Color.mi : .panel, in: Capsule())
                        }.accessibilityIdentifier("kind\(k.rawValue)")
                    }
                }.padding(.horizontal, 12)
            }
            ScrollView {
                VStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            TextField("", text: $item.title, prompt: Text(item.kind.hint), axis: .vertical)
                                .accessibilityIdentifier("title").lineLimit(1...3)
                            if birthday {
                                Button {
                                    contacts = true
                                } label: {
                                    Image(systemName: "person.crop.circle.badge.plus")
                                }.accessibilityLabel("从通讯录选取生日")
                            }
                        }.frame(minHeight: 54)
                        if let (d, name) = parsed {
                            Button("识别为 \(d.short) \(d.clock) · \(name)") {
                                item.start = d
                                item.end = d.add(1, .hour)
                                item.title = name
                                changed = true
                            }.font(.caption).padding(.bottom, 10)
                        }
                    }.card()
                    timeFields
                    repeatFields
                    alertFields
                    if normal {
                        TextField("地点", text: $item.place).frame(height: 54).card()
                    }
                    if normal || birthday || item.kind == .anniversary {
                        TextField("请输入备注", text: $item.note, axis: .vertical).lineLimit(1...7).frame(minHeight: 54)
                            .card()
                    }
                    if normal && !destination { ExtraFields(item: $item) }
                    if normal && !existing && item.ticket == nil && store.showSystem && item.cycle != .work
                        && item.cycle != .lunar
                    {
                        HStack {
                            Text("日历账户")
                            Spacer()

                            Picker("日历账户", selection: $destination) {
                                Text("本地日历").tag(false)
                                if store.showSystem && item.cycle != .work && item.cycle != .lunar {
                                    Text("系统日历").tag(true)
                                }
                            }.labelsHidden().tint(.secondary)
                        }.frame(height: 54).card()
                    }
                    if !destination {
                        HStack {
                            Text("日程颜色")
                            Spacer()
                            ForEach(Color.colors.indices, id: \.self) { i in
                                Button {
                                    item.color = i
                                } label: {
                                    Circle().fill(Color.colors[i]).frame(width: 23, height: 23).overlay {
                                        if i == item.color {
                                            Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(
                                                .white)
                                        }
                                    }
                                }.accessibilityLabel("颜色 \(i+1)")
                            }
                        }.frame(height: 52).card()
                    } else {
                        Text("继续到系统编辑器选择日历和提醒。").font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(12)
            }.scrollDismissesKeyboard(.interactively).scrollIndicators(.hidden)
        }.font(.system(size: 16, weight: .medium)).background(Color.canvas).tint(.mi)
            .sheet(isPresented: $contacts) {
                ContactChoice { name, date in
                    item.title = name
                    if let date {
                        item.start = date
                        item.end = date
                    } else {
                        error = "该联系人未填写生日，请手动设置日期。"
                    }
                    contacts = false
                }
            }
            .sheet(isPresented: $system) {
                SystemEditor(store: store, item: item, completion: { saved in if saved { dismiss() } })
            }
            .errorAlert($error)
    }
    var timeFields: some View {
        VStack(spacing: 0) {
            if normal {
                Toggle("全天事件", isOn: $item.allDay).frame(height: 56).onChange(of: item.allDay) { _, all in
                    item.reminder = all ? 0 : 10
                    item.advance = false

                    if all && item.end.midnight > item.start.midnight
                        && item.end.timeIntervalSince(item.start) <= 3600
                    {
                        item.end = item.start
                    }
                    if !all && item.end <= item.start { item.end = item.start.add(1, .hour) }
                }
            }
            DatePicker(
                normal ? "开始" : "时间",
                selection: Binding(
                    get: { item.start },
                    set: { value in
                        changed = true
                        let delta = max(3600, item.end.timeIntervalSince(item.start))
                        item.start = value

                        item.end = normal ? value.addingTimeInterval(delta) : value
                    }), in: allowedDates, displayedComponents: item.allDay ? .date : [.date, .hourAndMinute]
            ).frame(height: 56)
            if normal {
                DatePicker(
                    "结束", selection: $item.end, in: allowedDates,
                    displayedComponents: item.allDay ? .date : [.date, .hourAndMinute]
                ).frame(height: 56)
            }
        }.card()
    }
    var repeatFields: some View {
        VStack(spacing: 0) {
            HStack {
                Text(normal || item.kind == .countdown ? "重复" : "历法")
                Spacer()
                Menu {
                    ForEach(cycles, id: \.self) { c in
                        Button(normal || item.kind == .countdown ? c.rawValue : c == .lunar ? "农历" : "公历") {
                            item.cycle = c
                            item.interval = 1
                            item.until = nil

                            if c == .lunar || c == .work { destination = false }
                        }
                    }
                } label: {
                    HStack {
                        Text(
                            normal || item.kind == .countdown
                                ? item.cycle.rawValue : item.cycle == .lunar ? "农历" : "公历")

                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                    }
                }.accessibilityIdentifier("cycle")
            }.frame(height: 52)
            if item.cycle == .lunar { Text("农历" + Almanac.shared.info(item.start).title).padding(.bottom, 12) }
            if normal && item.cycle != .never {
                if item.cycle != .work && item.cycle != .lunar {
                    Stepper(
                        "间隔  \(item.interval) " + String(item.cycle.rawValue.suffix(1)), value: $item.interval,
                        in: 1...30
                    ).frame(height: 48)
                }
                Toggle(
                    "设置重复结束日期",
                    isOn: Binding(
                        get: { item.until != nil }, set: { item.until = $0 ? item.start.add(1, .year) : nil })
                ).frame(height: 50)
                if let until = item.until {
                    DatePicker(
                        "截止", selection: Binding(get: { until }, set: { item.until = $0 }), displayedComponents: .date
                    ).frame(height: 52)
                }
            }
        }.tint(.secondary).card()
    }
    var alertFields: some View {
        VStack(spacing: 0) {
            if item.allDay {
                DisclosureGroup(isExpanded: $notify) {
                    Toggle("当天提醒", isOn: Binding(get: { item.reminder >= 0 }, set: { item.reminder = $0 ? 0 : -1 }))
                        .frame(height: 48)
                    if item.reminder >= 0 {
                        Toggle("提前3天", isOn: $item.advance).frame(height: 48)
                        DatePicker(
                            "提醒时间",
                            selection: Binding(
                                get: { Date().at(item.minute) },
                                set: {
                                    item.minute =
                                        greg.component(.hour, from: $0) * 60 + greg.component(.minute, from: $0)
                                }), displayedComponents: .hourAndMinute
                        ).frame(height: 48)
                    }
                } label: {
                    HStack {
                        Text("提醒").foregroundStyle(Color.primary)
                        Spacer()

                        Text(
                            item.reminder < 0
                                ? "不提醒" : (item.advance ? "提前3天, " : "") + "当天" + Date().at(item.minute).clock
                        ).foregroundStyle(.secondary).font(.system(size: 14))
                    }.frame(height: 54)
                }
            } else {
                HStack {
                    Text("提醒")
                    Spacer()
                    ReminderMenu(value: $item.reminder)
                }.frame(height: 56)
            }
            Toggle("闹钟提醒", isOn: $item.alarm).frame(height: 56)
            if normal && !item.allDay { Toggle("倒计时提醒", isOn: $item.timer).frame(height: 56) }
            if item.alarm || (item.timer && !item.allDay) {
                Text("到点闹钟通过有声通知提醒，倒计时在开始前 5 分钟通知。受静音和专注模式影响。").font(.caption).foregroundStyle(.secondary).padding(
                    .bottom, 12)
            }
        }.card()
    }
}
struct ReminderMenu: View {
    @Binding var value: Int
    var body: some View {
        Picker("提前提醒", selection: $value) {
            ForEach([-1, 0, 5, 10, 15, 30, 60, 120, 1440], id: \.self) { n in
                Text(n == -1 ? "不提醒" : n == 0 ? "开始时" : n == 1440 ? "1天前" : "\(n)分钟前").tag(n)
            }
        }.labelsHidden().tint(.secondary)
    }
}
struct ContactChoice: UIViewControllerRepresentable {
    var finish: (String, Date?) -> Void
    class Delegate: NSObject, CNContactPickerDelegate {
        let owner: ContactChoice
        init(_ p: ContactChoice) { owner = p }
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            let b = contact.birthday
            let date = b.flatMap { c -> Date? in
                guard let m = c.month, let d = c.day else { return nil }
                return .make(c.year ?? 2000, m, d)
            }
            owner.finish(CNContactFormatter.string(from: contact, style: .fullName) ?? "", date)
        }
    }
    func makeCoordinator() -> Delegate { Delegate(self) }
    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let vc = CNContactPickerViewController()
        vc.delegate = context.coordinator

        vc.displayedPropertyKeys = [CNContactBirthdayKey]
        return vc
    }
    func updateUIViewController(_ vc: CNContactPickerViewController, context: Context) {}
}
