import SwiftUI

struct EventDetail: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let event: Occurrence
    @State var edit = false
    @State var confirm = false
    var item: Entry { event.entry }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(item.label).font(.title2.bold()).foregroundStyle(item.tint).textSelection(.enabled)
                    LabeledContent("日期", value: event.begin.label)
                    LabeledContent("时间", value: event.period)
                    if item.kind != .normal { Text(event.caption).foregroundStyle(item.tint) }
                    if item.cycle != .never {
                        LabeledContent(
                            "重复", value: item.cycle.rawValue + (item.interval > 1 ? " · 间隔 \(item.interval)" : ""))
                        if let until = item.until { LabeledContent("截止", value: until.label) }
                    }
                    if !item.place.isEmpty {
                        Button {
                            if let url = URL(
                                string: "https://maps.apple.com/?q="
                                    + (item.place.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""))
                            {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            Label(item.place, systemImage: "mappin.and.ellipse")
                        }
                    }
                    if let ticket = item.ticket {
                        Label(ticket.category.rawValue, systemImage: ticket.category.symbol)
                        ForEach(ticket.category.fields, id: \.self) { name in
                            if let value = ticket.fields[name], !value.isEmpty { LabeledContent(name, value: value) }
                        }
                    }
                    if !item.note.isEmpty { Text(item.note).textSelection(.enabled) }
                    if item.reminder >= 0 {
                        LabeledContent(
                            "提醒",
                            value: item.allDay
                                ? (item.advance ? "提前3天、当天 " : "当天 ") + Date().at(item.minute).clock
                                : item.reminder == 0 ? "开始时" : "提前 \(item.reminder) 分钟")
                    }
                    if let source = item.source { LabeledContent("订阅日历", value: URL(string: source)?.host ?? "订阅") }
                }
                Section {
                    ShareLink(
                        item: "\(item.label)\n\(event.begin.label) \(event.period)\n\(item.place)\n\(item.note)"
                    ) { Label("分享日程", systemImage: "square.and.arrow.up") }
                    if !item.external {
                        Button("删除", role: .destructive) { confirm = true }.accessibilityIdentifier("delete")
                    }
                }
            }.navigationTitle(item.kind.rawValue + "详情").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                    if !item.external {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("编辑") { edit = true }.accessibilityIdentifier("edit")
                        }
                    }
                }.sheet(isPresented: $edit) {
                    Editor(item: item, existing: true) { dismiss() }.presentationDragIndicator(.visible)
                }
                .confirmationDialog("删除日程？", isPresented: $confirm, titleVisibility: .visible) {
                    if item.cycle != .never {
                        Button("仅删除本次", role: .destructive) { if store.erase(item, only: event.begin) { dismiss() } }
                    }
                    Button(item.cycle == .never ? "确认删除" : "删除全部重复日程", role: .destructive) {
                        if store.erase(item) { dismiss() }
                    }
                }
        }
    }
}
struct Advice: View {
    let date: Date
    var body: some View {
        let text = Almanac.shared.advice(date)
        if text.count == 2 {
            ForEach(0..<2, id: \.self) { i in
                HStack(alignment: .top, spacing: 10) {
                    Text(i == 0 ? "宜" : "忌").foregroundStyle(i == 0 ? Color.green : .red).bold()
                    Text(text[i].isEmpty ? "无" : text[i]).lineSpacing(4)
                }.font(.system(size: 14)).padding(.vertical, 5)
            }
        }
    }
}
struct DayDetails: View {
    @State var date: Date
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: Store
    var body: some View {
        NavigationStack {
            let day = Almanac.shared.info(date)
            List {
                Section {
                    Text(day.title).font(.title2.bold()).foregroundStyle(Color.mi)
                    Text(day.cycle)
                    if !day.term.isEmpty { Text(day.term) }
                    if !day.holiday.isEmpty { Text(day.holiday) }
                    if !day.flag.isEmpty { Text(day.flag == "班" ? "调休上班" : "假期休息") }
                }
                NavigationLink("节日与提醒") { FestivalSettings() }
                Section("黄历宜忌") { Advice(date: date) }
                Section("近期节日和节气") {
                    ForEach(Almanac.shared.upcoming(date, count: 6), id: \.1) { d, t in
                        Button {
                            date = d
                        } label: {
                            LabeledContent(t, value: d.label)
                        }
                    }
                }
            }.navigationTitle(date.label).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("查看当天") {
                        store.selection = date
                        dismiss()
                    }
                }
        }
    }
}
