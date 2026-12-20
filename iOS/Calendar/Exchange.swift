import SwiftUI
import UniformTypeIdentifiers

struct Backup: FileDocument {
    static var readableContentTypes: [UTType] { [.json, ICS.type] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
extension Store {
    func merge(_ incoming: [Entry], subscription: String? = nil) -> Int {
        var values = subscription.map { s in entries.filter { $0.source != s } } ?? entries
        var ids = Set(values.map(\.id))
        var keys = Set(values.map { "\($0.label)|\($0.start.timeIntervalSince1970)|\($0.source ?? "")" })
        let before = values.count
        for var e in incoming {
            if let subscription {
                e.source = subscription
                e.id = UUID()
                e.color = 5
                e.reminder = -1
            }
            guard ids.insert(e.id).inserted,
                keys.insert("\(e.label)|\(e.start.timeIntervalSince1970)|\(e.source ?? "")").inserted
            else { continue }
            values.append(e)
        }
        return persist(values) ? values.count - before : 0
    }
    func subscribe(_ address: String) async throws -> Int {
        guard let url = URL(string: address), url.scheme == "https", url.host != nil else {
            throw CalendarFailure("请输入 HTTPS 日历地址。")
        }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let res = response as? HTTPURLResponse, res.statusCode == 200 else { throw CalendarFailure("日历下载失败。") }
        return try merge(ICS.read(data), subscription: address)
    }
}
struct ImportView: View {
    let url: URL
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var entries = [Entry]()
    @State var problem: String?
    var body: some View {
        NavigationStack {
            List {
                if let problem {
                    Text(problem)
                } else {
                    Text("共 \(entries.count) 条，导入时跳过重复日程。")
                    ForEach(entries.prefix(100)) { e in LabeledContent(e.title, value: e.start.short) }
                }
            }.navigationTitle("导入日程").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("导入") {
                            let count = store.merge(entries)
                            if count > 0 { store.schedule(ask: true) }
                            dismiss()
                        }.disabled(entries.isEmpty)
                    }
                }
        }.task {
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                if url.pathExtension.lowercased() == "json" {
                    let values = try JSONDecoder().decode([Entry].self, from: data)
                    guard values.count <= 5000,
                        values.allSatisfy({
                            (0..<7).contains($0.color) && (1...30).contains($0.interval)
                                && (0..<1440).contains($0.minute) && (-1...525600).contains($0.reminder)
                                && $0.systemID == nil && allowedDates.contains($0.start) && $0.end >= $0.start
                                && $0.end <= allowedDates.upperBound
                        })
                    else { throw CalendarFailure("备份数据格式无效。") }
                    entries = values
                } else {
                    entries = try ICS.read(data)
                }
            } catch { problem = error.localizedDescription }
        }
    }
}
