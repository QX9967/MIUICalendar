import SwiftUI

struct ShiftSettings: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var from = Date().midnight
    @State private var length = 4
    @State private var shifts = Array(repeating: "", count: 30)
    @State private var times = Array(repeating: Date().at(480), count: 30)
    @State private var reminder = 30
    @State private var confirm = false
    @State private var remove = false
    @State private var loaded = false
    @State private var message: String?
    var shiftsInStore: [Entry] { store.entries.filter { $0.rosterStart != nil } }
    var body: some View {
        Form {
            Section("轮班周期") {
                DatePicker("开始日期", selection: $from, in: allowedDates, displayedComponents: .date)
                Stepper("每 \(length) 天循环", value: $length, in: 1...30)
                HStack {
                    Text("提前提醒")
                    Spacer()
                    ReminderMenu(value: $reminder)
                }
            }
            Section {
                ForEach(0..<length, id: \.self) { i in
                    HStack {
                        Text("\(i+1)").foregroundStyle(.secondary).frame(width: 22)
                        TextField("休息", text: $shifts[i]).accessibilityIdentifier("shift\(i)")
                        if !shifts[i].isEmpty {
                            DatePicker("上班时间", selection: $times[i], displayedComponents: .hourAndMinute)
                                .labelsHidden()
                        }
                    }
                }
            } header: {
                Text("每天的班次")
            } footer: {
                Text("输入班次名称和开始时间，留空表示休息。每个班次在月历和时间轴上占一小时，可在日程中调整。")
            }
            Button("保存轮班") { if shiftsInStore.isEmpty { save() } else { confirm = true } }.disabled(
                shifts.prefix(length).allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty })
            if !shiftsInStore.isEmpty { Button("移除轮班日程", role: .destructive) { remove = true } }
        }.navigationTitle("轮班设置").navigationBarTitleDisplayMode(.inline)
            .onAppear {
                guard !loaded else { return }
                loaded = true
                guard let entry = shiftsInStore.first, let anchor = entry.rosterStart else { return }
                from = anchor
                length = entry.interval
                reminder = entry.reminder
                for e in shiftsInStore {
                    let i = anchor.days(to: e.start)

                    if shifts.indices.contains(i) {
                        shifts[i] = e.title
                        times[i] = e.start
                    }
                }
            }
            .confirmationDialog("替换此前生成的全部轮班日程？", isPresented: $confirm, titleVisibility: .visible) {
                Button("替换", role: .destructive) { save() }
            }
            .confirmationDialog("删除所有轮班记录和提醒？", isPresented: $remove, titleVisibility: .visible) {
                Button("移除", role: .destructive) {
                    if store.persist(store.entries.filter { $0.rosterStart == nil }) { dismiss() }
                }
            }
            .errorAlert($message)
    }
    func save() {
        var list = store.entries.filter { $0.rosterStart == nil }
        for i in 0..<length {
            let name = shifts[i].trimmingCharacters(in: .whitespaces)
            if name.isEmpty { continue }
            let time = times[i]
            let start = from.add(i).at(greg.component(.hour, from: time) * 60 + greg.component(.minute, from: time))
            guard allowedDates.contains(start) else {
                message = "日期超出范围"
                return
            }
            var e = Entry(day: start)
            e.title = name
            e.start = start
            e.end = start.add(1, .hour)
            e.cycle = .daily
            e.interval = length

            e.color = 5
            e.reminder = reminder
            e.rosterStart = from.midnight
            list.append(e)
        }
        if store.persist(list) {
            store.schedule(ask: reminder >= 0)
            dismiss()
        }
    }
}
