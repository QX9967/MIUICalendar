import SwiftUI

extension View {
    func dateDialog(isPresented: Binding<Bool>, date: Date, lunar: Bool = false, confirm: @escaping (Date) -> Void)
        -> some View
    {
        modifier(DateDialogHost(presented: isPresented, date: date, lunar: lunar, confirm: confirm))
    }
    func miAction(primary: Bool = true, height: CGFloat = 48) -> some View {
        font(.system(size: 16, weight: .medium))
            .foregroundStyle(primary ? Color.white : Color.primary)
            .frame(maxWidth: .infinity).frame(height: height)
            .background(primary ? Color.mi : Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
    }
}
private struct DateDialogHost: ViewModifier {
    @Binding var presented: Bool
    let date: Date, lunar: Bool, confirm: (Date) -> Void
    @Environment(\.accessibilityReduceMotion) var reduced
    func body(content: Content) -> some View {
        content.disabled(presented).accessibilityHidden(presented)
            .overlay {
                ZStack(alignment: .bottom) {
                    if presented {
                        Color.black.opacity(0.20).ignoresSafeArea().onTapGesture { presented = false }
                            .accessibilityHidden(true).transition(.opacity)
                    }
                    if presented {
                        DateDialog(date: date.clipped.midnight, lunar: lunar) { chosen in
                            presented = false
                            if let chosen { confirm(chosen) }
                        }
                        .padding(.horizontal, 12).padding(.bottom, 4)
                        .transition(reduced ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(presented)
            }
            .animation(reduced ? nil : .smooth(duration: 0.27), value: presented)
    }
}

private struct DateDialog: View {
    @State var date: Date
    @State var lunar: Bool
    let finish: (Date?) -> Void

    var body: some View {
        let model = CalendarWheelModel(date, lunar: lunar)
        VStack(spacing: 0) {
            Text("选择日期").font(.system(size: 18, weight: .semibold))
            Button {
                date = Date().midnight
            } label: {
                Text("\(String(date.y))年\(date.short)星期\(weekdays[date.w])")
                    .font(.system(size: 16)).foregroundStyle(Color.secondaryText).padding(.top, 3)
            }.buttonStyle(.plain).accessibilityHint("轻点回到今天")
            HStack(spacing: 0) {
                column("年", model.years.map { String($0) }, model.year - model.years.lowerBound) { index in
                    date = model.changing(year: model.years.lowerBound + index)
                }.frame(maxWidth: .infinity)
                column(
                    "月", model.starts.map { lunar ? Almanac.shared.info($0).month : String(format: "%02d", $0.m) },
                    model.month
                ) {
                    date = model.changing(month: model.starts[$0])
                }.frame(maxWidth: .infinity)
                column(
                    "日", model.days.map { lunar ? Almanac.shared.info($0).lunar : String(format: "%02d", $0.d) },
                    model.day
                ) {
                    date = model.days[$0]
                }.frame(maxWidth: .infinity)
            }.padding(.top, 22)
            Toggle("农历", isOn: $lunar).tint(.mi).font(.system(size: 16, weight: .medium))
                .padding(.horizontal, 10).frame(height: 44).accessibilityIdentifier("lunarToggle")
            HStack(spacing: 12) {
                Button {
                    finish(nil)
                } label: {
                    Text("取消").miAction(primary: false)
                }
                Button {
                    finish(date)
                } label: {
                    Text("确定").miAction()
                }.accessibilityIdentifier("go")
            }.buttonStyle(.plain).padding(.top, 12)
        }
        .padding(24).background(Color.panel, in: RoundedRectangle(cornerRadius: 44, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 20, y: 12)
        .accessibilityAction(.escape) { finish(nil) }
    }
    private func column(_ name: String, _ labels: [String], _ index: Int, change: @escaping (Int) -> Void)
        -> some View
    {
        VStack(spacing: 4) {
            Text(name).font(.system(size: 17, weight: .semibold)).foregroundStyle(.secondary)
            DateColumn(labels: labels, index: index, change: change)
                .frame(height: 136).clipped()
                .accessibilityElement().accessibilityLabel(name).accessibilityValue(labels[index])
                .accessibilityIdentifier("wheel" + name)
                .accessibilityAdjustableAction { direction in
                    let next = index + (direction == .increment ? 1 : -1)
                    if labels.indices.contains(next) { change(next) }
                }
        }
    }
}

// Three independent scroll views let the selected row use blue type without a system selection bar.
private struct DateColumn: UIViewRepresentable {
    let labels: [String], index: Int, change: (Int) -> Void
    func makeUIView(context: Context) -> Wheel { Wheel() }
    func updateUIView(_ view: Wheel, context: Context) { view.configure(self) }

    final class Wheel: UIScrollView, UIScrollViewDelegate {
        let step: CGFloat = 46
        private var data: DateColumn?
        private var selection = -1
        private var alignSelection = true
        private let cells = (0..<5).map { _ in UILabel() }
        private let feedback = UISelectionFeedbackGenerator()
        init() {
            super.init(frame: .zero)
            delegate = self
            showsVerticalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            decelerationRate = .fast
            for label in cells {
                label.textAlignment = .center
                label.adjustsFontSizeToFitWidth = true
                label.minimumScaleFactor = 0.7
                addSubview(label)
            }
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))
        }
        required init?(coder: NSCoder) { fatalError() }
        func configure(_ column: DateColumn) {
            let replace = column.labels != data?.labels || selection != column.index
            data = column
            if replace {
                selection = column.index
                alignSelection = true
                setNeedsLayout()
            }
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            guard let data else { return }
            let size = CGSize(width: bounds.width, height: bounds.height + step * CGFloat(data.labels.count - 1))
            guard bounds.height > 0 else { return }
            if contentSize != size {
                alignSelection = true
                contentSize = size
            }
            if alignSelection {
                setContentOffset(CGPoint(x: 0, y: CGFloat(selection) * step), animated: false)
                alignSelection = false
            }
            let center = Int((contentOffset.y / step).rounded())
            for (slot, label) in cells.enumerated() {
                let row = center + slot - 2
                label.isHidden = !data.labels.indices.contains(row)
                if label.isHidden { continue }
                let active = row == center
                label.text = data.labels[row]
                label.frame = CGRect(
                    x: 0, y: (bounds.height - step) / 2 + step * CGFloat(row), width: bounds.width, height: step)
                label.textColor = active ? UIColor(Color.mi) : UIColor(Color.secondaryText)
                label.font = .systemFont(ofSize: active ? 23 : 18, weight: active ? .semibold : .medium)
            }
        }
        @objc func tapped(_ sender: UITapGestureRecognizer) {
            let row = Int(((sender.location(in: self).y - bounds.height / 2) / step).rounded())
            guard data?.labels.indices.contains(row) == true else { return }
            setContentOffset(.init(x: 0, y: CGFloat(row) * step), animated: true)
        }
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard !alignSelection, let data, bounds.height > 0, window != nil else { return }
            let row = Int((contentOffset.y / step).rounded())
            if row != selection && data.labels.indices.contains(row) {
                selection = row
                feedback.selectionChanged()
                data.change(row)
            }
        }
        func scrollViewWillEndDragging(
            _ scrollView: UIScrollView, withVelocity velocity: CGPoint,
            targetContentOffset target: UnsafeMutablePointer<CGPoint>
        ) {
            target.pointee.y = min(
                contentSize.height - bounds.height, max(0, (target.pointee.y / step).rounded() * step))
        }
    }
}
