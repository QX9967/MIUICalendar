import SwiftUI

struct TextImport: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: Store
    @State var raw = ""
    @State var draft: Entry?
    var body: some View {
        Form {
            Section {
                TextField("粘贴车票、航班、酒店、电影、账单或日程文本", text: $raw, axis: .vertical).lineLimit(6...14)
            } footer: {
                Text("仅分析你输入的文字。请在保存前核对日期、时间和识别内容。")
            }
            Button("提取日程") {
                draft = Ticket.parse(raw, day: store.selection)
            }.disabled(raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }.navigationTitle("从文本导入").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $draft) { e in Editor(item: e) { dismiss() }.presentationDragIndicator(.visible) }
    }
}

struct ExtraFields: View {
    @Binding var item: Entry
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("日程类型")
                Spacer()
                Menu {
                    Button("普通日程") { item.ticket = nil }
                    ForEach(Category.allCases, id: \.self) { c in
                        Button {
                            if item.ticket?.category != c { item.ticket = Ticket(category: c) }
                        } label: {
                            Label(c.rawValue, systemImage: c.symbol)
                        }
                    }
                } label: {
                    HStack {
                        Text(item.ticket?.category.rawValue ?? "普通日程")
                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                    }
                }
                .tint(.secondary)
            }.frame(height: 54)
            if let ticket = item.ticket {
                ForEach(ticket.category.fields, id: \.self) { field in
                    HStack {
                        Text(field)
                        TextField(
                            "选填",
                            text: Binding(
                                get: { item.ticket?.fields[field] ?? "" }, set: { item.ticket?.fields[field] = $0 })
                        ).multilineTextAlignment(.trailing)
                    }.frame(height: 48)
                }
            }
        }.card()
    }
}
