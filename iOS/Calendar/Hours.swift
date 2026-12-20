import SwiftUI

struct HoursPage: View {
    let date: Date, week: Bool, first: Int, pick: (Date) -> Void, open: (Occurrence) -> Void,
        create: (Date, Int) -> Void
    @EnvironmentObject var store: Store
    @State var scale: CGFloat = 60
    @GestureState var zoom: CGFloat = 1
    var body: some View {
        let start = date.week(first)
        let days = week ? (0..<7).map { start.add($0) } : [date]
        let height = max(44, min(120, scale * zoom))
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                if week { Spacer().frame(width: 42) }
                ForEach(0..<7, id: \.self) { i in
                    let d = start.add(i)
                    Button {
                        pick(d)
                    } label: {
                        VStack(spacing: 3) {
                            Text(weekdays[d.w]).font(.caption)
                            Text(String(d.d)).font(.system(size: 18, weight: .medium))
                            Text(Almanac.shared.info(d).caption).font(.system(size: 10)).minimumScaleFactor(0.65)
                                .lineLimit(1)
                        }.frame(maxWidth: .infinity).padding(.vertical, 6).foregroundStyle(
                            d == date ? .white : (d.w == 0 || d.w == 6) ? Color.mi : .primary
                        )
                        .background(d == date ? Color.mi : .clear, in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 4)
            HStack(alignment: .top, spacing: 0) {
                Text("全天").font(.caption2).foregroundStyle(.secondary).frame(width: 42)
                ForEach(days, id: \.self) { day in
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(store.list(day).filter { $0.entry.allDay }) { o in
                                Button {
                                    open(o)
                                } label: {
                                    Text(o.entry.label).font(.caption).lineLimit(1).frame(maxWidth: .infinity)
                                        .padding(.vertical, 3).background(
                                            o.entry.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 4))
                                }
                                .buttonStyle(.plain)
                            }
                        }.frame(maxWidth: .infinity)
                    }.scrollIndicators(.hidden).frame(maxHeight: 64)
                }
            }.fixedSize(horizontal: false, vertical: true).padding(.vertical, 7)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    HStack(alignment: .top, spacing: 0) {
                        VStack(spacing: 0) {
                            ForEach(0..<24, id: \.self) { h in
                                Text(String(format: "%02d:00", h)).font(.system(size: 10)).foregroundStyle(.secondary)
                                    .frame(width: 42, height: height, alignment: .top).id(h)
                            }
                        }
                        ForEach(days, id: \.self) { day in
                            HourColumn(
                                day: day, items: store.list(day).filter { !$0.entry.allDay }, height: height,
                                open: open, create: create)
                        }
                    }.padding(.bottom, 92)
                }.scrollIndicators(.hidden).onAppear { proxy.scrollTo(7, anchor: .top) }
                    .simultaneousGesture(
                        MagnifyGesture().updating($zoom) { v, z, _ in z = v.magnification }.onEnded { v in
                            scale = min(120, max(44, scale * v.magnification))
                        })
            }
        }.background(Color.paper)
    }
}
struct HourColumn: View {
    let day: Date, items: [Occurrence], height: CGFloat
    let open: (Occurrence) -> Void, create: (Date, Int) -> Void
    func y(_ d: Date) -> CGFloat {
        if d.midnight < day { return 0 }
        if d.midnight > day { return 24 * height }
        return height * (CGFloat(greg.component(.hour, from: d)) + CGFloat(greg.component(.minute, from: d)) / 60)
    }
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(0..<24, id: \.self) { hour in
                        Button {
                            create(day, hour)
                        } label: {
                            Rectangle().fill(.clear).frame(maxWidth: .infinity).frame(height: height).overlay(
                                alignment: .top
                            ) { Rectangle().fill(Color.secondary.opacity(0.19)).frame(height: 0.6) }.contentShape(
                                Rectangle())
                        }.accessibilityLabel("\(day.short)\(hour)点新建日程")
                    }
                }.frame(maxWidth: .infinity).overlay(alignment: .leading) {
                    Rectangle().fill(Color.secondary.opacity(0.19)).frame(width: 0.6)
                }
                ForEach(items) { o in
                    let overlap = items.filter { $0.begin < o.finish && $0.finish > o.begin }
                    let column = overlap.firstIndex(where: { $0.id == o.id }) ?? 0
                    let width = g.size.width / CGFloat(max(1, overlap.count))
                    let h = max(19, y(o.finish) - y(o.begin))
                    Button {
                        open(o)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(o.entry.label).font(.system(size: 12, weight: .medium))
                            if h > 39 { Text(o.begin.clock).font(.system(size: 10)) }
                        }.padding(3).frame(width: max(1, width - 1), height: h, alignment: .topLeading).background(
                            o.entry.tint.opacity(0.22), in: RoundedRectangle(cornerRadius: 5)
                        ).clipped()
                    }.buttonStyle(.plain).offset(x: CGFloat(column) * width, y: y(o.begin))
                }
                if greg.isDateInToday(day) {
                    TimelineView(.everyMinute) { ctx in
                        Rectangle().fill(.red).frame(height: 1).overlay(alignment: .leading) {
                            Circle().fill(.red).frame(width: 6, height: 6)
                        }.offset(y: y(ctx.date))
                    }.allowsHitTesting(false)
                }
            }
        }.frame(height: height * 24)
    }
}
