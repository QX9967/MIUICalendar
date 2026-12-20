import SwiftUI
import UserNotifications

struct FestivalSettings: View {
    @EnvironmentObject private var store: Store
    private var clock: Binding<Date> {
        Binding(
            get: { Date().at(store.preferences.minute) },
            set: {
                store.preferences.minute = greg.component(.hour, from: $0) * 60 + greg.component(.minute, from: $0)
            })
    }
    private var status: String {
        let archive = store.archive
        if let message = store.syncError { return message }
        if store.syncing { return "正在检查节日、节气和休班表…" }
        guard let date = archive.checked else { return "尚未联网检查，使用内置数据" }
        let time = date.short + " " + date.clock
        let count = archive.updated.count
        if count == 0 { return time + " 未获取有效更新，沿用缓存或内置数据" }
        return time + (count == 6 ? " 已更新全部 6 项" : " 已更新 \(count)/6 项，其余沿用原数据")
    }

    var body: some View {
        Form {
            Section {
                Toggle("节日和纪念日", isOn: $store.preferences.holidays).accessibilityIdentifier("holidayToggle")
                Toggle("二十四节气", isOn: $store.preferences.terms).accessibilityIdentifier("termToggle")
                DatePicker("当天提醒时间", selection: clock, displayedComponents: .hourAndMinute)
                    .environment(\.locale, cn)
                if store.preferences.enabled {
                    if store.authorization == .denied {
                        Button("通知已关闭，前往系统设置") {
                            UIApplication.shared.open(URL(string: UIApplication.openNotificationSettingsURLString)!)
                        }.accessibilityIdentifier("notificationDenied")
                    } else if let error = store.reminderError {
                        Text(error).foregroundStyle(.red)
                    } else if let plan = store.nextFestival {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("下一次提醒").font(.footnote).foregroundStyle(.secondary)
                            Text(plan.date.short + " " + plan.date.clock + " · " + plan.title)
                                .foregroundStyle(Color.mi).accessibilityIdentifier("festivalNext")
                        }
                    } else if store.authorization == .authorized {
                        Text("暂无已排定的节日提醒").foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("当天提醒")
            } footer: {
                Text("同一天只提醒一次。首次开启时如已过时间，会补发今天的提醒。请定期打开日历以续排通知。")
            }
            Section {
                Button {
                    store.updateFestivals(manual: true)
                } label: {
                    HStack {
                        Text("立即更新")
                        Spacer()
                        if store.syncing { ProgressView() }
                    }
                }.disabled(store.syncing).accessibilityIdentifier("refreshFestivals")
                Text(status).font(.footnote).foregroundStyle(.secondary).accessibilityIdentifier("syncStatus")
                ForEach([Date().y, Date().y + 1], id: \.self) { year in
                    let data = store.archive.years[year]
                    let sources = [
                        ("节日", data?.names != nil),
                        ("节气", data?.terms != nil),
                        ("休班", data?.schedule != nil),
                    ]
                    VStack(alignment: .leading, spacing: 8) {
                        Text(String(year) + "年").font(.headline)
                        HStack {
                            ForEach(sources, id: \.0) { title, cached in
                                let latest = store.archive.updated.contains(String(year) + title)
                                let fallback = title == "休班" && !Almanac.shared.hasDaysOff(year) ? "待发布" : "内置"
                                VStack(spacing: 4) {
                                    Text(title)
                                    Text(latest ? "已更新" : cached ? "已缓存" : fallback).font(.caption)
                                        .foregroundStyle(latest ? Color.mi : .secondaryText)
                                }.frame(maxWidth: .infinity)
                            }
                        }
                    }.padding(.vertical, 4)
                }
            } header: {
                Text("在线数据")
            } footer: {
                Text("进入前台时每天自动检查今年和明年。常用公历、农历节日保留本地规则，联网补充部分节日和纪念日。放假安排以国务院办公厅通知为准。")
            }
            Section("数据来源") {
                Link("节日和节气 · ChinaCalendar", destination: URL(string: "https://github.com/YangH9/ChinaCalendar")!)
                Link("放假调休 · holiday-cn", destination: URL(string: "https://github.com/NateScarlet/holiday-cn")!)
            }
        }.navigationTitle("节日与提醒").navigationBarTitleDisplayMode(.inline)
    }
}
