import SwiftUI

struct WeekLabels: View {
    var first: Int
    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                Text(weekdays[(first + i) % 7]).font(.system(size: 12)).frame(maxWidth: .infinity)
            }
        }
        .frame(height: 34)
    }
}
struct MonthPage: UIViewControllerRepresentable {
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) var reduced
    @AppStorage("outside") var outside = true
    @AppStorage("lunar") var lunar = true
    @AppStorage("festivals") var festivals = true
    @AppStorage("weekNumber") var weekNumber = false
    @AppStorage("off") var off = true
    @AppStorage("advice") var advice = false
    let date: Date, today: Date, first: Int
    @Binding var level: Int
    let navigate: (Date) -> Void
    let pick: (Date) -> Void, open: (Occurrence) -> Void, details: (Date) -> Void, create: (Date) -> Void
    func makeUIViewController(context: Context) -> MonthMotionController { MonthMotionController() }
    func updateUIViewController(_ controller: MonthMotionController, context: Context) {
        controller.update(self, revision: store.calendarRevision)
    }
    var cards: some View {
        DateCards(
            date: date, showLunar: lunar, festivals: festivals, advice: advice,
            pick: pick, open: open, details: details, create: create
        )
        .environmentObject(store).environment(\.locale, cn)
    }
    func monthGrid(_ grid: [Date], anchor: Date, focus: Int, height: CGFloat, index: Int) -> some View {
        VStack(spacing: 0) {
            ForEach(0..<(grid.count / 7), id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { col in
                        let d = grid[row * 7 + col]
                        let muted = d.m != anchor.m && level != 0
                        let events = store.list(d)
                        DayCell(
                            date: d, selected: index == 0 && d.key == anchor.key, events: events,
                            expanded: level == 2,
                            lunar: lunar, festivals: festivals, off: off, height: height, open: open
                        )
                        .opacity(muted ? outside ? 0.22 : 0 : 1)
                        .overlay(alignment: .topLeading) {
                            if col == 0 && weekNumber {
                                Text("\(Calendar(identifier:.iso8601).component(.weekOfYear,from:d))")
                                    .font(.system(size: 8)).foregroundStyle(.tertiary)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { if !muted || outside { pick(d) } }
                        .onLongPressGesture { if !muted || outside { create(d) } }
                        .accessibilityElement(children: .combine).accessibilityLabel(d.label)
                        .accessibilityIdentifier("date\(d.key)")
                        .accessibilityAddTraits(d.key == anchor.key ? .isSelected : [])
                        .accessibilityHidden((level == 0 && row != focus) || (muted && !outside))
                        .allowsHitTesting((level != 0 || row == focus) && (!muted || outside))
                    }
                }.frame(maxHeight: .infinity, alignment: .top)
            }
        }.padding(.horizontal, 7)
    }
}
struct DateCards: View {
    @EnvironmentObject var store: Store
    let date: Date
    let showLunar: Bool, festivals: Bool, advice: Bool
    let pick: (Date) -> Void, open: (Occurrence) -> Void, details: (Date) -> Void, create: (Date) -> Void
    var body: some View {
        VStack(spacing: 12) {
            let items = store.list(date)
            if !items.isEmpty {
                VStack(spacing: 0) {
                    ForEach(items) { o in
                        Button {
                            open(o)
                        } label: {
                            AgendaRow(o: o)
                        }.buttonStyle(.plain)
                    }
                }.card()
            }
            let info = Almanac.shared.info(date)
            if showLunar {
                Button {
                    details(date)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(info.title).font(.system(size: 25, weight: .bold)).foregroundStyle(
                            Color.mi)
                        Text(info.cycle).font(.system(size: 14)).foregroundStyle(Color.secondaryText)
                        if advice { Advice(date: date) }
                    }.padding(.vertical, 14).card()
                }.buttonStyle(.plain).accessibilityIdentifier("almanac")
            }
            if festivals {
                VStack(spacing: 0) {
                    ForEach(Almanac.shared.upcoming(date), id: \.1) { day, name in
                        Button {
                            if day == date { details(day) } else { pick(day) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(name).font(.system(size: 17, weight: .medium))
                                    Text(
                                        (Almanac.solarTerms.contains(name)
                                            ? Almanac.shared.info(day).title : day.short) + " | 周"
                                            + weekdays[day.w]
                                    ).font(.system(size: 14)).foregroundStyle(Color.secondaryText)
                                }
                                Spacer()
                                if day != date {
                                    Text("\(date.days(to:day))天").fontWeight(.medium).foregroundStyle(
                                        .secondary)
                                }
                            }.frame(height: 61).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityIdentifier("festival" + String(day.key))
                    }
                }.padding(.vertical, 6).card()
            }
            if items.isEmpty && !showLunar && !festivals {
                Button("添加日程") { create(date) }.frame(height: 60)
            }
        }.padding(12).padding(.bottom, greg.isDateInToday(date) ? 75 : 146)
    }
}
struct DayCell: View {
    let date: Date, selected: Bool, events: [Occurrence], expanded: Bool, lunar: Bool, festivals: Bool, off: Bool,
        height: CGFloat
    let open: (Occurrence) -> Void
    var body: some View {
        let info = Almanac.shared.info(date)
        let today = greg.isDateInToday(date)
        let accent = date.w == 0 || date.w == 6 || today || (off && info.flag == "休")
        let mark = off && !info.flag.isEmpty
        let rows = max(0, Int((height - 53) / 19))
        VStack(spacing: 2) {
            VStack(spacing: 0) {
                Text(String(date.d)).font(.system(size: 19)).foregroundStyle(
                    today ? .white : accent ? Color.mi : Color.primary)
                if lunar || (festivals && !info.festival.isEmpty) {
                    Text(festivals ? info.caption : info.small).font(.system(size: 10.5)).lineLimit(1)
                        .minimumScaleFactor(0.72).foregroundStyle(today ? .white : Color.secondaryText)
                }
            }.frame(maxWidth: .infinity).frame(height: min(50, height - 1)).background {
                RoundedRectangle(cornerRadius: 10).fill(
                    today ? Color.mi : mark ? Color.mi.opacity(0.09) : .clear)
            }.overlay {
                if selected && !today {
                    RoundedRectangle(cornerRadius: 10).strokeBorder(Color.mi, lineWidth: 1.5)
                }
            }.overlay(alignment: .topTrailing) {
                if mark {
                    Text(info.flag).font(.system(size: 9, weight: .bold)).foregroundStyle(.white).frame(
                        width: 14, height: 14
                    ).background(info.flag == "班" ? Color.orange : Color.mi, in: Circle())
                }
            }.overlay(alignment: .bottom) {
                if !events.isEmpty && (!expanded || rows == 0) {
                    Circle().fill(today ? .white : Color.secondary.opacity(0.65)).frame(width: 3, height: 3).padding(
                        .bottom, 2)
                }
            }
            if expanded && rows > 0 {
                ForEach(Array(events.prefix(rows))) { o in
                    Button {
                        open(o)
                    } label: {
                        Text(o.entry.label).font(.system(size: 11)).lineLimit(1).frame(maxWidth: .infinity).frame(
                            height: 17
                        ).background(o.entry.tint.opacity(0.22), in: RoundedRectangle(cornerRadius: 4))
                    }.buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
        }.padding(.horizontal, 3).frame(maxWidth: .infinity).frame(height: height).clipped()
    }
}
struct AgendaRow: View {
    let o: Occurrence
    var body: some View {
        HStack(spacing: 12) {
            Capsule().fill(o.entry.tint).frame(width: 4, height: 34)
            VStack(alignment: .leading, spacing: 4) {
                Text(o.entry.label).font(.system(size: 17, weight: .medium)).lineLimit(2)
                Text(o.caption + (o.entry.place.isEmpty ? "" : " · " + o.entry.place)).font(.system(size: 13))
                    .foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if o.entry.cycle != .never { Image(systemName: "repeat").font(.caption).foregroundStyle(.secondary) }
        }.padding(.vertical, 12).contentShape(Rectangle())
    }
}
struct YearGrid: View {
    let date: Date, first: Int, pick: (Date) -> Void
    var body: some View {
        GeometryReader { g in
            let width = (g.size.width - 56) / 3
            let h = (g.size.height - 70) / 4
            VStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { row in
                    HStack(spacing: 12) {
                        ForEach(1...3, id: \.self) { col in
                            let month = Date.make(date.y, row * 3 + col, 1)
                            Button {
                                pick(month.add(min(date.d, month.add(1, .month).add(-1).d) - 1))
                            } label: {
                                TinyMonth(month: month, first: first, selected: date).frame(width: width, height: h)
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel(month.m.description + "月")
                                .accessibilityIdentifier("month\(month.m)")
                        }
                    }
                }
            }.padding(.horizontal, 16).padding(.top, 8)
        }.background(Color.paper)
    }
}
struct TinyMonth: View {
    let month: Date, first: Int, selected: Date
    var body: some View {
        let cells = month.grid(first)
        Canvas { ctx, size in
            let dx = size.width / 7
            let dy = min(17, (size.height - 32) / 7)
            let title = Text("\(month.m)月").font(.system(size: min(19, dy + 5), weight: .medium)).foregroundStyle(
                month.m == selected.m ? Color.mi : Color.primary)
            ctx.draw(title, at: CGPoint(x: 2, y: 0), anchor: .topLeading)
            for i in 0..<(cells.count + 7) {
                let x = (CGFloat(i % 7) + 0.5) * dx
                let y = 27 + (CGFloat(i / 7) + 0.5) * dy
                let p = CGPoint(x: x, y: y)
                let day = i < 7 ? nil : cells[i - 7]
                if let day, day.m != month.m { continue }
                let w = (first + i) % 7
                let sel = day == selected
                let text = day.map { String($0.d) } ?? weekdays[w]
                if sel {
                    ctx.fill(
                        Path(
                            roundedRect: CGRect(x: x - dx / 2, y: y - dy / 2, width: dx, height: dy), cornerRadius: 3),
                        with: .color(.mi))
                }
                let color: Color = sel ? .white : (i >= 7 && (w == 0 || w == 6)) ? .mi : .primary
                ctx.draw(Text(text).font(.system(size: min(10, dx * 0.61, dy * 0.82))).foregroundStyle(color), at: p)
                if let day, day.chinese.day == 1 {
                    ctx.fill(
                        Path(
                            roundedRect: CGRect(x: x - 3.5, y: y + dy / 2 - 2, width: 7, height: 1.5), cornerRadius: 1
                        ), with: .color(day.chinese.month == 1 ? .red : .mi))
                }
            }
        }
    }
}
