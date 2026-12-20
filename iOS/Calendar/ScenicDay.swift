import SwiftUI

struct ScenicDay: View {
    @AppStorage("festivals") private var festivals = true
    let date: Date, pick: (Date) -> Void, open: (Occurrence) -> Void, details: (Date) -> Void, choose: () -> Void
    let create: (Date) -> Void
    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    let landscape = DayLandscape.forDate(date)
                    let info = Almanac.shared.info(date)
                    let width = geo.size.width - 24
                    let height = min(width * 1.56, geo.size.height * 0.79)
                    picture(width: width, height: height, info: info, landscape: landscape)
                    DateCards(
                        date: date, showLunar: false, festivals: festivals, advice: false, pick: pick, open: open,
                        details: details, create: create)
                }
            }.scrollIndicators(.hidden)
        }
    }
    private func picture(width: CGFloat, height: CGFloat, info: DayInfo, landscape: DayLandscape) -> some View {
        let label = [date.label, info.title, landscape.caption].joined(separator: " ")
        return ZStack {
            LandscapePhoto(name: landscape.file)
                .frame(width: width, height: height).clipped()
            LinearGradient(
                colors: [
                    .black.opacity(0.24), .black.opacity(0.11), .clear, .clear, .black.opacity(0.28),
                ], startPoint: .top, endPoint: .bottom)
            overlay(width: width, info: info, landscape: landscape)
        }.frame(width: width, height: height).clipShape(RoundedRectangle(cornerRadius: 24))
            .contentShape(Rectangle()).onTapGesture(perform: choose)
            .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
            .accessibilityAction { choose() }.accessibilityIdentifier("landscape").accessibilityLabel(
                label
            )
            .accessibilityHint("选择日期").padding(.top, 6)
    }
    private func overlay(width: CGFloat, info: DayInfo, landscape: DayLandscape) -> some View {
        let cycle = info.cycle.components(separatedBy: " ").dropFirst().joined(separator: " ")
        return VStack(alignment: .leading, spacing: 6) {
            Text(String(format: "%d/%02d", date.y, date.m)).font(.system(size: 22))
            HStack(alignment: .bottom) {
                Text(String(date.d)).font(.custom("Didot", size: width * 0.235))
                    .frame(height: width * 0.2)
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Text("星期" + weekdays[date.w])
                    Text(info.title)
                    Text(cycle)
                }.font(.system(size: 14)).opacity(0.9)
            }.padding(.top, 8)
            Spacer()
            Text(landscape.caption).font(.system(size: 14)).opacity(0.94)
        }.foregroundStyle(.white).shadow(color: .black.opacity(0.16), radius: 3, y: 1)
            .padding(.horizontal, 26).padding(.vertical, 28)
    }
}

private struct LandscapePhoto: View {
    let name: String
    @State private var loaded: UIImage?
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 3
        return cache
    }()
    var body: some View {
        ZStack {
            Color(red: 0.25, green: 0.40, blue: 0.55)
            if let photo = loaded ?? Self.cache.object(forKey: name as NSString) {
                Image(uiImage: photo).resizable().scaledToFill()
            }
        }.task(id: name) {
            if let cached = Self.cache.object(forKey: name as NSString) {
                loaded = cached
                return
            }
            guard let path = Bundle.main.path(forResource: "Scenic" + name, ofType: "jpg"),
                let source = UIImage(contentsOfFile: path)
            else { return }
            let image = await source.byPreparingForDisplay() ?? source
            guard !Task.isCancelled else { return }
            Self.cache.setObject(image, forKey: name as NSString)
            loaded = image
        }
    }
}
