import EventKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @AppStorage("first") var first = 1
    @AppStorage("outside") var outside = true
    @AppStorage("lunar") var lunar = true
    @AppStorage("festivals") var festivals = true
    @AppStorage("weekNumber") var weekNumber = false
    @AppStorage("off") var off = true
    @AppStorage("advice") var advice = false
    @AppStorage("theme") var theme = 0
    @AppStorage("defaultReminder") var reminder = 10
    @State var problem: String?
    @State var picker = false
    @State var output = false
    @State var asJSON = true
    @State var file: Backup?
    @State var input: URL?
    @State var address = ""
    @State var busy = false
    @State var unsubscribe: String?
    func write(_ backup: Bool) {
        do {
            let items = store.entries.filter { $0.source == nil }
            file = try Backup(data: backup ? JSONEncoder().encode(items) : ICS.export(items))
            asJSON = backup
            output = true
        } catch { problem = error.localizedDescription }
    }
    func fetch(_ url: String) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let n = try await store.subscribe(url)
                address = ""
                problem = "已更新 \(n) 条订阅日程。"
            } catch {
                problem = error.localizedDescription
            }
        }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("常规设置") {
                    Picker("外观", selection: $theme) {
                        Text("跟随系统").tag(0)
                        Text("浅色").tag(1)
                        Text("深色").tag(2)
                    }
                    Picker("一周开始日", selection: $first) {
                        ForEach([1, 0, 6], id: \.self) { Text("周" + weekdays[$0]).tag($0) }
                    }
                    HStack {
                        Text("默认提前提醒时间")
                        Spacer()
                        ReminderMenu(value: $reminder)
                    }
                    DateIconSetting()
                    Button("通知与权限设置") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }
                }
                Section("功能设置") {
                    NavigationLink("节日与提醒") { FestivalSettings() }
                    NavigationLink("轮班设置") { ShiftSettings() }
                    NavigationLink("从文本导入") { TextImport() }
                }
                Section("月盘设置") {
                    Toggle("显示跨月日期", isOn: $outside)
                    Toggle("显示周数", isOn: $weekNumber)
                    Toggle("显示农历", isOn: $lunar)
                    if lunar { Toggle("显示黄历宜忌", isOn: $advice) }
                    Toggle("显示节日", isOn: $festivals)
                    Toggle("显示放假和调休", isOn: $off)
                }
                Section {
                    Toggle(
                        "系统日历",
                        isOn: Binding(
                            get: { store.showSystem },
                            set: { v in
                                Task {
                                    do { try await store.connect(v) } catch { problem = error.localizedDescription }
                                }
                            })
                    ).accessibilityIdentifier("systemCalendar")
                    ForEach(store.calendars, id: \.calendarIdentifier) { cal in
                        let id = cal.calendarIdentifier
                        Toggle(
                            cal.title,
                            isOn: Binding(
                                get: { !store.hidden.contains(id) },
                                set: { v in
                                    if v { store.hidden.remove(id) } else { store.hidden.insert(id) }
                                    UserDefaults.standard.set(Array(store.hidden), forKey: "hidden")
                                    store.refresh()
                                }))
                    }
                } header: {
                    Text("日历账户")
                } footer: {
                    Text("启用后可查看系统中已设置的 iCloud、CalDAV 等账户。使用系统编辑器确认变更。")
                }
                Section {
                    Button("导入 ICS 或恢复本地备份") { picker = true }
                    Button("导出本地日程为 ICS") { write(false) }
                    Button("备份本地日程（JSON）") { write(true) }
                } header: {
                    Text("导入和导出")
                } footer: {
                    Text("完整保留生日、提醒和重复规则请使用 JSON。ICS 仅保留通用字段，工作日与农历重复只导出首日。")
                }
                Section("订阅日历") {
                    TextField("https://", text: $address).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .keyboardType(.URL)
                    Button("添加订阅") { fetch(address) }.disabled(busy || address.isEmpty)
                    if busy { ProgressView() }
                    ForEach(Array(Set(store.entries.compactMap(\.source))).sorted(), id: \.self) { source in
                        HStack {
                            Text(URL(string: source)?.host ?? "订阅").lineLimit(1)
                            Spacer()
                            Button("刷新") { fetch(source) }.disabled(busy)
                            Button("移除", role: .destructive) { unsubscribe = source }
                        }.buttonStyle(.borderless)
                    }
                }
                Section("关于日历") {
                    LabeledContent(
                        "版本",
                        value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                            ?? "—")
                    Text("农历及黄历支持 1901–2100 年。内置 2011–2027 年休班表，可在「节日与提醒」联网更新。").font(.footnote).foregroundStyle(
                        .secondary)
                }
            }.navigationTitle("设置").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("完成") { dismiss() } }
        }.errorAlert($problem)
            .confirmationDialog(
                "移除此订阅及其日程？",
                isPresented: Binding(get: { unsubscribe != nil }, set: { if !$0 { unsubscribe = nil } }),
                titleVisibility: .visible
            ) {
                Button("移除订阅", role: .destructive) {
                    if let s = unsubscribe { store.persist(store.entries.filter { $0.source != s }) }
                }
            }
            .fileImporter(isPresented: $picker, allowedContentTypes: [.json, ICS.type]) { result in
                do { input = try result.get() } catch { problem = error.localizedDescription }
            }
            .sheet(isPresented: Binding(get: { input != nil }, set: { if !$0 { input = nil } })) {
                if let input { ImportView(url: input) }
            }
            .fileExporter(
                isPresented: $output, document: file, contentType: asJSON ? .json : ICS.type,
                defaultFilename: "日历-\(Date().key)"
            ) { result in if case .failure(let error) = result { problem = error.localizedDescription } }
    }
}
