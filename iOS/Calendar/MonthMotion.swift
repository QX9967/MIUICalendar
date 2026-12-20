import SwiftUI
import UIKit

/// Gesture samples only change view geometry. The three grids are prepared at rest.
@MainActor final class MonthMotionController: UIViewController, UIGestureRecognizerDelegate {
    private typealias Host = UIHostingController<AnyView>
    private let panel = UIView(), viewport = UIView(), ribbon = UIView()
    private let handle = UIButton(type: .custom), line = UIView()
    private let list = UIScrollView()
    private let week = Host(rootView: AnyView(EmptyView()))
    private let cards = Host(rootView: AnyView(EmptyView()))
    private let grids = (-1...1).map { _ in Host(rootView: AnyView(EmptyView())) }
    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(track(_:)))
    private var input: MonthPage!
    private var signature: Signature?
    private var sizes = [Geometry]()
    private var horizontal = false, settling = false, ignoreSwipe = false
    private var height: CGFloat = 0
    private let folded: CGFloat = 51
    private var width: CGFloat { view.bounds.width }
    private var full: CGFloat { max(300, view.bounds.height - 124) }
    private var regular: CGFloat { sizes[1].regular }
    private var level: Int { signature?.level ?? 1 }
    private var target: CGFloat { [folded, regular, full][level] }
    private var lastBounds: CGSize = .zero
    #if DEBUG && targetEnvironment(simulator)
        private let sample = MotionSample()
    #endif

    private struct Signature: Equatable {
        let date: Date, today: Date, first: Int, level: Int, revision: Int, options: [Bool]
    }
    private struct Geometry {
        let anchor: Date, rows: Int, focus: Int, regular: CGFloat
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.clipsToBounds = true
        panel.backgroundColor = .systemBackground
        panel.layer.cornerRadius = 18
        panel.layer.cornerCurve = .continuous
        panel.layer.maskedCorners = [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        view.addSubview(panel)
        embed(week, in: panel)
        panel.addSubview(viewport)
        viewport.clipsToBounds = true
        viewport.addSubview(ribbon)
        for (i, grid) in grids.enumerated() {
            embed(grid, in: ribbon)
            grid.view.accessibilityElementsHidden = i != 1
            grid.view.isUserInteractionEnabled = i == 1
        }
        panel.addSubview(handle)
        handle.addSubview(line)
        line.backgroundColor = .tertiarySystemFill
        line.layer.cornerRadius = 2
        line.isUserInteractionEnabled = false
        handle.accessibilityLabel = "切换月盘高度"
        handle.accessibilityIdentifier = "handle"
        handle.addTarget(self, action: #selector(toggleLevel), for: .touchUpInside)
        view.addSubview(list)
        list.contentInsetAdjustmentBehavior = .never
        list.showsVerticalScrollIndicator = false
        list.alwaysBounceVertical = true
        list.scrollsToTop = false
        embed(cards, in: list)
        cards.sizingOptions = .intrinsicContentSize
        let content = cards.view!
        content.translatesAutoresizingMaskIntoConstraints = false
        let guide = list.contentLayoutGuide
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            content.topAnchor.constraint(equalTo: guide.topAnchor),
            content.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            content.widthAnchor.constraint(equalTo: list.frameLayoutGuide.widthAnchor),
        ])
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        view.addGestureRecognizer(pan)
        list.panGestureRecognizer.require(toFail: pan)
    }

    private func embed(_ child: Host, in parent: UIView) {
        addChild(child)
        child.safeAreaRegions = []
        child.view.backgroundColor = .clear
        parent.addSubview(child.view)
        child.didMove(toParent: self)
    }

    func update(_ page: MonthPage, revision: Int) {
        loadViewIfNeeded()
        input = page
        let key = Signature(
            date: page.date, today: page.today, first: page.first, level: page.level, revision: revision,
            options: [page.lunar, page.off, page.festivals, page.weekNumber, page.outside, page.advice])
        guard signature != key else { return }
        let old = signature
        signature = key
        if old?.first != page.first {
            week.rootView = AnyView(WeekLabels(first: page.first).padding(.horizontal, 7))
        }
        if old?.date != page.date || old?.revision != revision || old?.options != key.options
            || old?.today != key.today
        {
            cards.rootView = AnyView(page.cards)
        }
        if old?.date != page.date || level != 0 { list.setContentOffset(.zero, animated: false) }
        handle.accessibilityValue = ["收起", "常规", "展开"][level]
        if view.bounds.width > 0 && view.bounds.height > 0 {
            let changed = old != nil && old?.level != level
            reload(animate: changed)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard signature != nil, view.bounds.size != lastBounds, width > 0, view.bounds.height > 0 else { return }
        reload(animate: false)
    }

    private func reload(animate: Bool) {
        lastBounds = view.bounds.size
        week.view.frame = CGRect(x: 0, y: 0, width: width, height: 34)
        sizes.removeAll(keepingCapacity: true)
        for i in -1...1 {
            let anchor = input.date.add(i, level == 0 ? .weekOfYear : .month).clipped.midnight
            let days = anchor.grid(input.first)
            let rows = days.count / 7
            let focus = days[0].days(to: anchor) / 7
            // Keep the agenda stationary even across months of four, five and six weeks.
            let regular = min(360, max(300, view.bounds.height - 258))
            let pitch = regular / CGFloat(rows)
            sizes.append(Geometry(anchor: anchor, rows: rows, focus: focus, regular: regular))
            let cell = level == 2 ? full / CGFloat(rows) : min(51, pitch)
            let host = grids[i + 1]
            host.rootView = AnyView(input.monthGrid(days, anchor: anchor, focus: focus, height: cell, index: i))
        }
        ribbon.frame = CGRect(x: -width, y: 0, width: width * 3, height: full)
        if animate { snap(to: target) } else { layout(height: target) }
    }

    private func layout(height h: CGFloat) {
        height = h
        panel.frame = CGRect(x: 0, y: 0, width: width, height: h + 58)
        viewport.frame = CGRect(x: 0, y: 34, width: width, height: h)
        let progress = max(0, min(1, (regular - h) / (regular - folded)))
        for (i, g) in sizes.enumerated() {
            let offset = progress * CGFloat(g.focus) * (g.regular / CGFloat(g.rows))
            grids[i].view.frame = CGRect(x: CGFloat(i) * width, y: -offset, width: width, height: max(h, g.regular))
        }
        handle.frame = CGRect(x: 0, y: 34 + h, width: width, height: 24)
        line.frame = CGRect(x: (width - 36) / 2, y: 10, width: 36, height: 4)
        // The list moves as one layer. Its content and scroll extent are laid out once.
        list.frame = CGRect(x: 0, y: h + 58, width: width, height: max(0, view.bounds.height - folded - 58))
        list.alpha = min(1, max(0, (full - h) / 52))
        list.accessibilityElementsHidden = h >= full - 1
    }

    @objc private func toggleLevel() {
        guard !settling else { return }
        input.level = level == 1 ? 0 : 1
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === pan, !settling, !sizes.isEmpty else { return false }
        let v = pan.velocity(in: view)
        let point = pan.location(in: view)
        let start = point.y - pan.translation(in: view).y
        horizontal = abs(v.x) > abs(v.y)
        // Consume horizontal card drags to cancel the pending button tap without navigating.
        ignoreSwipe = horizontal && !((viewport.frame.minY...viewport.frame.maxY).contains(start))
        if horizontal { return true }
        // While collapsed, scrolling the agenda takes precedence until it reaches its top.
        if start > panel.frame.maxY && level == 0 && (v.y < 0 || list.contentOffset.y > 0.5) { return false }
        return true
    }

    @objc private func track(_ gesture: UIPanGestureRecognizer) {
        guard !sizes.isEmpty, !ignoreSwipe else { return }
        let t = gesture.translation(in: view)
        let v = gesture.velocity(in: view)
        switch gesture.state {
        case .began, .changed:
            #if DEBUG && targetEnvironment(simulator)
                if gesture.state == .began { sample.begin(horizontal ? "grid" : "fold") }
            #endif
            if horizontal {
                let blocked = sizes[t.x < 0 ? 2 : 0].anchor == input.date
                ribbon.frame.origin.x = -width + max(-width, min(width, t.x * (blocked ? 0.15 : 1)))
            } else {
                let low = level == 2 ? regular : folded
                let high = level == 0 ? regular : full
                layout(height: min(high, max(low, target + t.y)))
            }
        case .ended, .cancelled, .failed:
            let ended = gesture.state == .ended
            if horizontal {
                let projected = t.x + v.x * 0.16
                let go = ended && abs(t.x) >= 12 && abs(projected) > width * 0.23
                let step = go ? (projected < 0 ? 1 : -1) : 0
                let destination = sizes[step + 1].anchor
                slide(step: destination == input.date ? 0 : step, date: destination)
            } else {
                let commit = ended && abs(t.y) > 12 && abs(t.y + v.y * 0.12) > 42
                let next = commit ? max(0, min(2, level + (t.y > 0 ? 1 : -1))) : level
                let endHeight = [folded, regular, full][next]
                snap(to: endHeight) { [weak self] in
                    guard let self, next != self.level else { return }
                    self.input.level = next
                }
            }
        default: break
        }
    }

    private func snap(to final: CGFloat, completion: (() -> Void)? = nil) {
        guard abs(height - final) > 0.25 else {
            layout(height: final)
            #if DEBUG && targetEnvironment(simulator)
                sample.end()
            #endif
            completion?()
            return
        }
        animate(duration: 0.28, changes: { self.layout(height: final) }, completion: completion)
    }

    private func slide(step: Int, date: Date) {
        let end = -width * CGFloat(1 + step)
        let remaining = abs(end - ribbon.frame.minX) / width
        animate(
            duration: min(0.28, max(0.10, remaining * 0.32)),
            changes: {
                self.ribbon.frame.origin.x = end
            }
        ) { [weak self] in
            if step != 0 { self?.input.navigate(date) }
        }
    }

    private func animate(duration: TimeInterval, changes: @escaping () -> Void, completion: (() -> Void)?) {
        settling = true
        UIView.animate(
            withDuration: input.reduced ? 0 : duration, delay: 0,
            options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction], animations: changes
        ) { [weak self] _ in
            self?.settling = false
            #if DEBUG && targetEnvironment(simulator)
                self?.sample.end()
            #endif
            completion?()
        }
    }
}

#if DEBUG && targetEnvironment(simulator)
    /// QA only. Display-link callback intervals measure main-run-loop cadence, not rendered GPU frames.
    @MainActor private final class MotionSample: NSObject {
        var frameLink: CADisplayLink?
        var times = [CFTimeInterval]()
        var tag = ""
        func begin(_ name: String) {
            guard ProcessInfo.processInfo.environment["CALENDAR_UI_SESSION"] != nil else { return }
            end()
            tag = name
            let link = CADisplayLink(target: self, selector: #selector(tick))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            frameLink = link
        }
        @objc func tick() {
            times.append(CACurrentMediaTime())
            if times.count > 360 { end() }
        }
        func end() {
            frameLink?.invalidate()
            frameLink = nil
            defer { times.removeAll(keepingCapacity: true) }
            guard times.count > 3, let id = ProcessInfo.processInfo.environment["CALENDAR_UI_SESSION"],
                UUID(uuidString: id) != nil
            else { return }
            let intervals = zip(times.dropFirst(), times).map { ($0 - $1) * 1000 }
            let line = tag + " " + intervals.map { String(format: "%.2f", $0) }.joined(separator: " ") + "\n"
            let url = URL.temporaryDirectory.appending(path: "motion-" + id + ".txt")
            try? ((try? String(contentsOf: url)) ?? "").appending(line).write(
                to: url, atomically: true, encoding: .utf8)
        }
    }
#endif
