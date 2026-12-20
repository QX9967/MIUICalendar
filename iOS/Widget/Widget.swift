import SwiftUI
import WidgetKit

struct DateEntry: TimelineEntry { var date: Date }
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> DateEntry { DateEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (DateEntry) -> Void) {
        completion(DateEntry(date: Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DateEntry>) -> Void) {
        completion(
            Timeline(
                entries: (0..<7).map { DateEntry(date: Date().midnight.add($0)) },
                policy: .after(Date().midnight.add(6))))
    }
}
struct WidgetView: View {
    let date: Date
    @Environment(\.widgetFamily) var family
    var body: some View {
        let d = Almanac.shared.info(date)
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(date.m)月 · 周" + weekdays[date.w]).font(.subheadline.bold()).foregroundStyle(.blue)
                Text(String(date.d)).font(.system(size: 44, weight: .medium))
                Text(d.title).font(.subheadline)
                Text(d.festival.isEmpty ? String(d.cycle.prefix(4)) : d.festival).font(.caption2).foregroundStyle(
                    .secondary
                ).lineLimit(1)
            }
            Spacer()
            if family != .systemSmall {
                let days = date.grid(1)
                Grid(horizontalSpacing: 3, verticalSpacing: 3) {
                    ForEach(0..<(days.count / 7), id: \.self) { i in
                        GridRow {
                            ForEach(0..<7, id: \.self) { j in
                                let value = days[i * 7 + j]
                                Text(value.m == date.m ? String(value.d) : "").font(.system(size: 11)).frame(
                                    width: 21, height: 18
                                ).foregroundStyle(value.key == date.key ? .white : j > 4 ? Color.blue : .primary)
                                    .background(
                                        value.key == date.key ? Color.blue : .clear,
                                        in: RoundedRectangle(cornerRadius: 5))
                            }
                        }
                    }
                }
            }
        }.containerBackground(.background, for: .widget).widgetURL(URL(string: "miuical://date/\(date.key)"))
    }
}
@main struct CalendarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MonthCalendar", provider: Provider()) { entry in WidgetView(date: entry.date) }
            .configurationDisplayName("日历").description("今天的农历、节日和月历").supportedFamilies([
                .systemSmall, .systemMedium,
            ])
    }
}
