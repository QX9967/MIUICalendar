import SwiftUI

extension Color {
    fileprivate static let toolBackground = Color(
        uiColor: UIColor {
            UIColor(white: $0.userInterfaceStyle == .dark ? 0.055 : 0.952, alpha: 1)
        })
}
private struct ToolHeader: View {
    @Environment(\.dismiss) var dismiss
    var title = ""
    var filtered = false
    var filters: (() -> Void)?
    var body: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left").font(.system(size: 22, weight: .regular)).frame(
                    width: 44, height: 44)
            }.accessibilityLabel("返回").accessibilityIdentifier("back")
            Spacer()
            if let filters {
                Button(action: filters) {
                    Image(systemName: "ellipsis").rotationEffect(.degrees(90))
                        .font(.system(size: 22)).frame(width: 44, height: 44)
                        .foregroundStyle(filtered ? Color.mi : Color.primary)
                }.accessibilityLabel("筛选日程").accessibilityIdentifier("filters")
            }
        }.buttonStyle(.plain).padding(.horizontal, 10)
            .overlay { Text(title).font(.system(size: 18, weight: .semibold)) }
    }
}

extension View {
    fileprivate func toolPage(back: @escaping () -> Void) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color.toolBackground.ignoresSafeArea())
            .simultaneousGesture(
                DragGesture(minimumDistance: 22).onEnded { gesture in
                    if gesture.startLocation.x < 22
                        && gesture.translation.width > max(80, abs(gesture.translation.height) * 2)
                    {
                        back()
                    }
                })
    }
}

struct Calculator: View {
    @State var date: Date
    @State private var end = Date().midnight
    @State private var mode = 0
    @State private var forward = true
    @State private var amount = ""
    @State private var unit = 0
    @State private var include = false
    @State private var lunar = false
    @State private var showDate = false
    @State private var editingEnd = false
    @State private var result: Date?
    @State private var error: String?
    @FocusState private var typing: Bool
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    private let modes = ["日期推算", "日期间隔", "公农历换算"]
    private let units = ["天", "周", "月", "年"]
    private var actionTitle: String { ["开始推算", "计算间隔", "开始换算"][mode] }
    private func calculate() {
        typing = false
        result = nil
        if mode == 1 {
            result = end
            return
        }
        if mode == 2 {
            result = date
            return
        }
        guard let n = Int(amount), n >= 0, n <= [73050, 10436, 2400, 200][unit],
            let value = greg.date(
                byAdding: [.day, .weekOfYear, .month, .year][unit], value: forward ? n : -n, to: date),
            allowedDates.contains(value)
        else {
            error = "请输入非负整数，推算结果需在 1901 至 2100 年之间。"
            return
        }
        result = value.midnight
    }
    private func dateRow(_ title: String, _ day: Date, isEnd: Bool = false) -> some View {
        Button {
            typing = false
            editingEnd = isEnd
            showDate = true
        } label: {
            HStack {
                Text(title).font(.system(size: 16, weight: .medium))
                Spacer()
                Text(mode == 2 && lunar ? lunarName(day) : String(format: "%04d/%02d/%02d", day.y, day.m, day.d))
                    .font(.system(size: 15)).padding(.horizontal, 9).padding(.vertical, 5)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }.frame(height: 55).card().contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier(isEnd ? "endDate" : "startDate")
    }
    private func lunarName(_ day: Date) -> String {
        String(CalendarWheelModel(day, lunar: true).year) + "年" + Almanac.shared.info(day).title
    }
    private var offsetRow: some View {
        HStack {
            TextField(
                "", text: $amount,
                prompt: Text("请输入" + units[unit] + "数").foregroundColor(Color.secondaryText.opacity(0.8))
            )
            .keyboardType(.numberPad).focused($typing).accessibilityIdentifier("number")
            .font(.system(size: 16, weight: .medium))
            Menu {
                Picker("方向", selection: $forward) {
                    Text("往后推").tag(true)
                    Text("往前推").tag(false)
                }
                Picker("单位", selection: $unit) {
                    ForEach(units.indices, id: \.self) { i in Text(units[i]).tag(i) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text((unit == 0 ? "" : units[unit] + " · ") + (forward ? "往后推" : "往前推"))
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }.font(.system(size: 14)).foregroundStyle(.secondary).frame(height: 44)
            }.tint(Color.secondaryText).accessibilityIdentifier("direction")
        }.frame(height: 55).card()
    }
    var body: some View {
        VStack(spacing: 0) {
            ToolHeader(title: modes[mode])
            HStack(spacing: 12) {
                ForEach(modes.indices, id: \.self) { i in
                    Button {
                        typing = false
                        mode = i
                    } label: {
                        Text(modes[i]).font(.system(size: 14, weight: mode == i ? .semibold : .regular))
                            .foregroundStyle(mode == i ? Color.white : Color.secondaryText)
                            .lineLimit(1).minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity).frame(height: 40)
                            .background(mode == i ? Color.mi : Color.panel, in: Capsule())
                    }.buttonStyle(.plain).accessibilityIdentifier("mode\(i)").accessibilityAddTraits(
                        mode == i ? .isSelected : [])
                }
            }.padding(12)
            ScrollView {
                VStack(spacing: 12) {
                    dateRow(mode == 2 ? (lunar ? "农历日期" : "公历日期") : "开始日期", date)
                    switch mode {
                    case 0: offsetRow
                    case 1:
                        dateRow("结束日期", end, isEnd: true)
                        Toggle("包括起始日期", isOn: $include).frame(height: 55).card()
                    default:
                        Toggle("按农历输入", isOn: $lunar).frame(height: 55).card()
                    }
                    if let result {
                        VStack(alignment: .leading, spacing: 8) {
                            let difference = abs(date.days(to: result)) + (include ? 1 : 0)
                            Text(
                                mode == 1
                                    ? "相隔 \(difference) 天" : mode == 2 && !lunar ? lunarName(result) : result.label
                            )
                            .font(.title2.bold()).foregroundStyle(Color.mi).accessibilityIdentifier("result")
                            Text(mode == 2 && !lunar ? result.label : lunarName(result)).foregroundStyle(
                                Color.secondaryText)
                            Button("查看日期") {
                                store.selection = result.midnight
                                store.tab = 1
                                dismiss()
                            }.padding(.vertical, 6)
                        }.padding(.vertical, 14).card()
                    }
                }.padding(.horizontal, 10)
            }.scrollDismissesKeyboard(.interactively)
            Button(action: calculate) { Text(actionTitle).miAction(height: 46) }.buttonStyle(.plain)
                .padding(.horizontal, 42).padding(.vertical, 10).accessibilityIdentifier("calculate")
        }
        .toolPage { dismiss() }
        .dateDialog(isPresented: $showDate, date: editingEnd ? end : date, lunar: mode == 2 && lunar) { selected in
            if editingEnd { end = selected } else { date = selected }
        }
        .onChange(of: mode) { result = nil }
        .onChange(of: date) { result = nil }
        .onChange(of: end) { result = nil }
        .onChange(of: amount) { result = nil }
        .onChange(of: unit) { result = nil }
        .onChange(of: forward) { result = nil }
        .onChange(of: lunar) { result = nil }
        .errorAlert($error)
    }
}

struct SearchView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State var query = ""
    @State var filter: Kind?
    @State var bounded = false
    @State var from = Date().midnight
    @State var to = Date().midnight.add(1, .month)
    var matches: [Occurrence] {
        store.all.compactMap { e -> Occurrence? in
            guard filter == nil || filter == e.kind,
                query.isEmpty
                    || ([e.label, e.place, e.note] + (e.ticket?.fields.values.map { $0 } ?? [])).contains(where: {
                        $0.localizedCaseInsensitiveContains(query)
                    })
            else { return nil }
            let start = bounded ? from.midnight : Date().midnight
            if !bounded && e.cycle != .never && e.until.map({ $0 < start }) == true { return e.occurrence(e.start) }
            if e.cycle == .never && !bounded { return e.occurrence(e.start) }
            var day = max(start, e.start.midnight)
            let end = bounded ? to.midnight : day.add(2, .year)
            while day <= end {
                if let val = e.instance(on: day) { return val }
                if e.cycle == .never || (e.until ?? .distantFuture) < day { break }
                day = day.add(1)
            }
            return bounded ? nil : e.occurrence(e.start)
        }.sorted { $0.begin < $1.begin }
    }
    @State private var filtering = false
    var body: some View {
        VStack(spacing: 0) {
            ToolHeader(filtered: filter != nil || bounded) { filtering = true }
            Text("搜索日程").font(.system(size: 31, weight: .medium)).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28).padding(.top, 16).padding(.bottom, 15)
            HStack(spacing: 11) {
                Image(systemName: "magnifyingglass").font(.system(size: 20)).foregroundStyle(.secondary)
                TextField("", text: $query, prompt: Text("搜索日程").foregroundColor(Color.secondaryText.opacity(0.62)))
                    .font(.system(size: 17)).submitLabel(.search).accessibilityIdentifier(
                        "query")
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("清空")
                }
            }.padding(.horizontal, 15).frame(height: 44).background(Color.primary.opacity(0.055), in: Capsule())
                .padding(.horizontal, 12)
            let groups = Dictionary(grouping: matches) { $0.begin.first }
            if groups.isEmpty {
                ContentUnavailableView("没有找到日程", systemImage: "calendar.badge.magnifyingglass")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(groups.keys.sorted(), id: \.self) { key in
                            Text("\(String(key.y))年\(key.m)月").font(.system(size: 17, weight: .semibold))
                                .padding(.leading, 16).padding(.top, 20)
                            ForEach(groups[key] ?? []) { o in
                                Button {
                                    store.selection = o.begin.clipped.midnight
                                    store.tab = 1
                                    dismiss()
                                } label: {
                                    HStack(spacing: 14) {
                                        VStack(spacing: 3) {
                                            Text(String(o.begin.d)).font(.system(size: 17, weight: .semibold))
                                            Text("周" + weekdays[o.begin.w]).font(.system(size: 14)).foregroundStyle(
                                                Color.secondaryText)
                                        }.frame(width: 30)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(o.entry.label).font(.system(size: 16, weight: .medium)).lineLimit(2)
                                            Text(o.period).font(.system(size: 14)).foregroundStyle(
                                                Color.secondaryText)
                                        }
                                        Spacer()
                                        Circle().fill(o.entry.tint).frame(width: 9, height: 9)
                                    }.padding(.vertical, 10).frame(minHeight: 69).card().contentShape(Rectangle())
                                }.buttonStyle(.plain).accessibilityIdentifier("searchHit")
                            }
                        }
                    }.padding(12)
                }.scrollDismissesKeyboard(.interactively)
            }
        }.toolPage { dismiss() }
            .sheet(isPresented: $filtering) {
                NavigationStack {
                    Form {
                        Picker("类型", selection: $filter) {
                            Text("全部").tag(Kind?.none)
                            ForEach(Kind.allCases, id: \.self) { kind in Text(kind.rawValue).tag(Optional(kind)) }
                        }
                        Toggle("限定日期", isOn: $bounded)
                        if bounded {
                            DatePicker("开始", selection: $from, in: allowedDates, displayedComponents: .date)
                            DatePicker(
                                "结束", selection: $to,
                                in: from.midnight...min(allowedDates.upperBound, from.add(5, .year)),
                                displayedComponents: .date)
                        }
                    }.navigationTitle("筛选日程").navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("重置") {
                                    filter = nil
                                    bounded = false
                                }
                            }
                            ToolbarItem(placement: .confirmationAction) { Button("完成") { filtering = false } }
                        }
                        .onChange(of: from) {
                            if to < from || to > from.add(5, .year) {
                                to = min(from.add(1, .month), allowedDates.upperBound)
                            }
                        }
                }.presentationDetents([.medium, .large])
            }
    }
}
