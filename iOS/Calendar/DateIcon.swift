import Foundation

enum DateIcon {
    // Matches scripts/DateIcons.swift. A nil selection tells UIKit to restore the primary icon.
    static func name(on date: Date) -> String { "DateW\(date.w)D\(date.d)" }
    static func alternate(on date: Date, primary: String?) -> String? {
        let target = name(on: date)
        return target == primary ? nil : target
    }
}

#if canImport(UIKit)
    import SwiftUI

    @MainActor final class IconSync: ObservableObject {
        static let shared = IconSync()
        @Published private(set) var error: String?
        private var changing = false

        func refresh() {
            let app = UIApplication.shared
            let defaults = UserDefaults.standard
            guard defaults.object(forKey: "syncDateIcon") == nil || defaults.bool(forKey: "syncDateIcon"),
                app.applicationState == .active, !changing
            else { return }
            let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
            let primary = (icons?["CFBundlePrimaryIcon"] as? [String: Any])?["CFBundleIconName"] as? String
            let requested = DateIcon.alternate(on: Date(), primary: primary)
            guard app.alternateIconName != requested else {
                if error != nil { error = nil }
                return
            }
            guard app.supportsAlternateIcons else {
                error = "此设备当前不支持切换图标。"
                return
            }
            changing = true
            app.setAlternateIconName(requested) { problem in
                Task { @MainActor in
                    self.changing = false
                    self.error = problem?.localizedDescription
                }
            }
        }
    }

    struct DateIconSetting: View {
        @AppStorage("syncDateIcon") private var enabled = true
        @ObservedObject private var sync = IconSync.shared

        var body: some View {
            VStack(alignment: .leading, spacing: 6) {
                Toggle("桌面图标显示今天", isOn: $enabled)
                    .accessibilityIdentifier("syncDateIcon")
                    .onChange(of: enabled) { _, on in if on { sync.refresh() } }
                Text(enabled ? "打开日历或前台跨天时更新。更换图标时 iOS 会提示。" : "已暂停更新，保留当前图标。")
                    .font(.footnote).foregroundStyle(.secondary)
                if enabled, let message = sync.error {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                    Button("重试更新图标") { sync.refresh() }.buttonStyle(.borderless)
                }
            }
        }
    }
#endif
