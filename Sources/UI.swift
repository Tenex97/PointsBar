import Cocoa
import UserNotifications

// MARK: - 配色

func dynamicColor(light: NSColor, dark: NSColor) -> NSColor {
    NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
    }
}

enum Palette {
    static let accent = NSColor(srgbRed: 0.06, green: 0.76, blue: 0.61, alpha: 1.0)      // #0FC29B
    static let accentSoft = NSColor(srgbRed: 0.37, green: 0.82, blue: 0.42, alpha: 1.0)  // #5FD06A
    static let gain = NSColor(srgbRed: 0.24, green: 0.53, blue: 0.93, alpha: 1.0)        // #3D87ED

    /// 把强调色按 fraction 叠到卡片底色上（0 = 卡片底色，1 = 纯强调色），
    /// 用于可点卡片的悬停/按下着色。不用 NSColor.blended(withFraction:of:)：
    /// 那个 fraction 指的是「参数色」的比例，方向正好相反，5% 会得到 95% 的强调色。
    static func tint(_ fraction: CGFloat) -> NSColor {
        let f = min(max(fraction, 0), 1)
        func mix(_ base: NSColor) -> NSColor {
            guard let a = accent.usingColorSpace(.sRGB),
                  let b = base.usingColorSpace(.sRGB) else { return base }
            return NSColor(srgbRed: b.redComponent + (a.redComponent - b.redComponent) * f,
                           green: b.greenComponent + (a.greenComponent - b.greenComponent) * f,
                           blue: b.blueComponent + (a.blueComponent - b.blueComponent) * f,
                           alpha: 1)
        }
        return dynamicColor(light: mix(.white),
                            dark: mix(NSColor(srgbRed: 0.149, green: 0.153, blue: 0.165, alpha: 1)))
    }

    static let canvas = dynamicColor(light: NSColor(srgbRed: 0.965, green: 0.969, blue: 0.976, alpha: 1),
                                     dark: NSColor(srgbRed: 0.106, green: 0.110, blue: 0.118, alpha: 1))
    static let card = dynamicColor(light: .white,
                                   dark: NSColor(srgbRed: 0.149, green: 0.153, blue: 0.165, alpha: 1))
    static let border = dynamicColor(light: NSColor(srgbRed: 0.886, green: 0.898, blue: 0.910, alpha: 1),
                                     dark: NSColor(srgbRed: 0.224, green: 0.231, blue: 0.247, alpha: 1))
    static let track = dynamicColor(light: NSColor(srgbRed: 0.918, green: 0.925, blue: 0.937, alpha: 1),
                                    dark: NSColor(srgbRed: 0.239, green: 0.247, blue: 0.263, alpha: 1))
    static let pill = dynamicColor(light: .white,
                                   dark: NSColor(srgbRed: 0.259, green: 0.267, blue: 0.286, alpha: 1))
    static let segBg = dynamicColor(light: NSColor(srgbRed: 0.941, green: 0.945, blue: 0.953, alpha: 1),
                                    dark: NSColor(srgbRed: 0.192, green: 0.200, blue: 0.216, alpha: 1))
    static let rowHover = dynamicColor(light: NSColor(srgbRed: 0.973, green: 0.976, blue: 0.980, alpha: 1),
                                       dark: NSColor(srgbRed: 0.192, green: 0.200, blue: 0.216, alpha: 1))
}

// MARK: - 格式化

func fmtNum(_ v: Double, decimals: Int = 1) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.minimumFractionDigits = 0
    f.maximumFractionDigits = decimals
    return f.string(from: NSNumber(value: v)) ?? "0"
}

func fmtFixed(_ v: Double, decimals: Int) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.minimumFractionDigits = decimals
    f.maximumFractionDigits = decimals
    return f.string(from: NSNumber(value: v)) ?? "0"
}

func measureText(_ s: String, size: CGFloat, weight: NSFont.Weight = .regular, mono: Bool = false) -> CGFloat {
    let font = mono ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
                    : NSFont.systemFont(ofSize: size, weight: weight)
    return (s as NSString).size(withAttributes: [.font: font]).width
}

func fmtCompact(_ v: Double) -> String {
    if v >= 10000 { return String(format: "%.1f万", v / 10000) }
    if v >= 1000 { return String(format: "%.0f", v) }
    return fmtNum(v, decimals: v < 10 ? 1 : 0)
}

func drawText(_ s: String, in rect: NSRect,
              size: CGFloat, weight: NSFont.Weight = .regular,
              color: NSColor, align: NSTextAlignment = .left, mono: Bool = false) {
    let style = NSMutableParagraphStyle()
    style.alignment = align
    style.lineBreakMode = .byTruncatingTail
    let font = mono ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
                    : NSFont.systemFont(ofSize: size, weight: weight)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .paragraphStyle: style
    ]
    (s as NSString).draw(in: rect, withAttributes: attrs)
}

func makeLabel(_ text: String,
                       size: CGFloat = 12,
                       weight: NSFont.Weight = .regular,
                       color: NSColor = .labelColor) -> NSTextField {
    let f = NSTextField(labelWithString: text)
    f.font = NSFont.systemFont(ofSize: size, weight: weight)
    f.textColor = color
    f.lineBreakMode = .byTruncatingTail
    f.cell?.truncatesLastVisibleLine = true
    return f
}

private func symbolView(_ name: String, size: CGFloat = 10, color: NSColor = .secondaryLabelColor) -> NSImageView {
    let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: .regular)
    let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
    let v = NSImageView()
    v.image = img
    v.contentTintColor = color
    v.imageScaling = .scaleProportionallyDown
    return v
}

private func hRow(_ views: [NSView], spacing: CGFloat = 8) -> NSStackView {
    let s = NSStackView(views: views)
    s.orientation = .horizontal
    s.spacing = spacing
    s.alignment = .centerY
    s.distribution = .fill
    return s
}

private func flexibleSpacer() -> NSView {
    let v = NSView()
    v.setContentHuggingPriority(NSLayoutConstraint.Priority(1), for: .horizontal)
    v.setContentCompressionResistancePriority(NSLayoutConstraint.Priority(1), for: .horizontal)
    return v
}

// MARK: - 卡片容器

class CardView: NSView {
    var cornerRadius: CGFloat = 10

    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.cornerRadius = cornerRadius
        layer?.backgroundColor = Palette.card.cgColor
        layer?.borderWidth = 1
        layer?.borderColor = Palette.border.cgColor
        layer?.masksToBounds = true
    }
}

/// 整块可点的卡片：悬停时描边转强调色、向外一层柔光，按下时底色染上强调色、光晕收拢，
/// 按下 90ms 后才真正触发动作——动作一执行面板就会整体重建，不延迟的话按下的那一帧
/// 会被新视图直接盖掉，等于没有反馈。
/// 只有 `interactive` 打开时才响应，已签到 / 请求中 / 未登录时仍当普通卡片用。
final class TapCardView: CardView {
    var onTap: (() -> Void)?
    var interactive = false {
        didSet {
            guard interactive != oldValue else { return }
            window?.invalidateCursorRects(for: self)
            if !interactive { pressed = false }
            syncHoverFromMouse()
            applyLook(animated: false)
        }
    }

    private var hovering = false {
        didSet { if hovering != oldValue { applyLook(animated: true) } }
    }
    private var pressed = false
    private var hoverArea: NSTrackingArea?
    private var pressSeq = 0

    /// 截图用：把可点卡片钉在悬停 / 按下态，方便对比发光和按压效果
    private var previewState: String? {
        let env = ProcessInfo.processInfo.environment
        if env["POINTSBAR_FORCE_HOVER"] == "1" { return "hover" }
        if env["POINTSBAR_FORCE_PRESS"] == "1" { return "press" }
        return nil
    }

    override func updateLayer() {
        super.updateLayer()
        // 发光要画到卡片边界之外，所以不能裁切子层；卡片内容本来都在边界内
        layer?.masksToBounds = false
        layer?.shadowColor = Palette.accent.cgColor
        layer?.shadowOffset = .zero
        layer?.shadowPath = glowPath()
        applyLook(animated: false)
    }

    override func layout() {
        super.layout()
        layer?.shadowPath = glowPath()
    }

    private func glowPath() -> CGPath? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        return CGPath(roundedRect: bounds, cornerWidth: cornerRadius,
                      cornerHeight: cornerRadius, transform: nil)
    }

    /// 悬停：淡绿底 + 强调色描边 + 14pt 外发光（紧一点、亮一点，像灯亮起来；
    /// 半径再大就会糊到上方标题区，看着发灰）
    /// 按下：底色加深到 18%、描边加粗到 1.6pt、发光收拢到 4pt（像压进面板里）
    private func applyLook(animated: Bool) {
        guard let l = layer else { return }
        let hot = interactive && hovering
        let down = interactive && pressed

        let bg: NSColor
        if down { bg = Palette.tint(0.18) }
        else if hot { bg = Palette.tint(0.07) }
        else { bg = Palette.card }

        let border = (hot || down) ? Palette.accent : Palette.border
        let borderWidth: CGFloat = down ? 1.6 : 1
        let radius: CGFloat = down ? 4 : (hot ? 14 : 0)
        let opacity: Float = down ? 0.62 : (hot ? 0.6 : 0)

        let write = {
            l.backgroundColor = bg.cgColor
            l.borderColor = border.cgColor
            l.borderWidth = borderWidth
            l.shadowRadius = radius
            l.shadowOpacity = opacity
        }

        guard animated else {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            write()
            CATransaction.commit()
            return
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = down ? 0.09 : 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            ctx.allowsImplicitAnimation = true
            write()
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let a = hoverArea { removeTrackingArea(a); hoverArea = nil }
        if interactive {
            let a = NSTrackingArea(rect: .zero,
                                   options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                   owner: self, userInfo: nil)
            addTrackingArea(a)
            hoverArea = a
        }
        if previewState == nil { syncHoverFromMouse() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        switch previewState {
        case "hover":
            hovering = true
        case "press":
            hovering = true
            pressed = true
            applyLook(animated: false)
        default:
            syncHoverFromMouse()
        }
    }

    /// 面板每次刷新都会重建视图，鼠标却没移动，不会再来一次 mouseEntered，
    /// 所以按当前指针位置补一次悬停状态，避免刷新后光晕凭空消失。
    private func syncHoverFromMouse() {
        guard interactive, let win = window else { hovering = false; return }
        let p = convert(win.mouseLocationOutsideOfEventStream, from: nil)
        hovering = bounds.contains(p)
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    override func resetCursorRects() {
        if interactive { addCursorRect(bounds, cursor: .pointingHand) }
    }

    override func mouseDown(with event: NSEvent) {
        guard interactive else { return super.mouseDown(with: event) }
        guard !pressed else { return }
        pressed = true
        applyLook(animated: true)

        pressSeq += 1
        let seq = pressSeq
        let action = onTap          // 卡片可能在这 90ms 内被重建掉，先把动作取出来
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { [weak self] in
            if let self = self, self.pressSeq == seq {
                self.pressed = false
                self.applyLook(animated: true)
            }
            action?()
        }
    }
}

// MARK: - 分段控件

// MARK: - 可点击控件：悬停/按下反馈

/// `isBordered = false` 的 NSButton 既不高亮也不改光标，点下去完全没有反馈，
/// 所以这里自己补：悬停变色 + 手型光标 + 按下变暗。
final class HoverButton: NSButton {
    var titleFont: NSFont = .systemFont(ofSize: 10.5) { didSet { applyStyle() } }
    var normalTitleColor: NSColor = .secondaryLabelColor { didSet { applyStyle() } }
    var hoverTitleColor: NSColor = Palette.accent { didSet { applyStyle() } }
    var normalTint: NSColor? = .tertiaryLabelColor { didSet { applyStyle() } }
    var hoverTint: NSColor? = Palette.accent { didSet { applyStyle() } }
    /// 弹出菜单类按钮按下时窗口会失去焦点，变暗看着多余，可以关掉
    var dimsWhenPressed = true

    private var hovering = false { didSet { if hovering != oldValue { applyStyle() } } }
    private var pressed = false { didSet { if pressed != oldValue { applyStyle() } } }
    private var hoverArea: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        title = ""          // NSButton 默认标题是 "Button"，纯图标按钮会把它画出来
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        isBordered = false
        title = ""
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let a = hoverArea { removeTrackingArea(a) }
        let a = NSTrackingArea(rect: .zero,
                               options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(a)
        hoverArea = a
    }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func mouseDown(with event: NSEvent) {
        pressed = true
        displayIfNeeded()      // 先把按下态画出来，再进 NSButton 自己的跟踪循环
        super.mouseDown(with: event)
        pressed = false
    }

    /// 只给离屏截图核对悬停效果，正常交互不会调用
    func previewHover(_ on: Bool) { hovering = on }

    private func applyStyle() {
        let active = hovering || pressed
        if let tint = active ? hoverTint : normalTint { contentTintColor = tint }
        if !title.isEmpty {
            let p = NSMutableParagraphStyle()
            p.alignment = alignment
            attributedTitle = NSAttributedString(string: title, attributes: [
                .font: titleFont,
                .foregroundColor: active ? hoverTitleColor : normalTitleColor,
                .paragraphStyle: p,
            ])
        }
        alphaValue = (pressed && dimsWhenPressed) ? 0.55 : 1.0
    }
}

// MARK: - 分段控件

final class SegmentedControl: NSView {
    var items: [String] = [] { didSet { needsDisplay = true; invalidateIntrinsicContentSize() } }
    var selectedIndex: Int = 0 { didSet { needsDisplay = true } }
    var itemWidth: CGFloat = 44
    var onSelect: ((Int) -> Void)?

    private var hoverIndex: Int? { didSet { if hoverIndex != oldValue { needsDisplay = true } } }
    private var hoverArea: NSTrackingArea?

    override var intrinsicContentSize: NSSize {
        NSSize(width: itemWidth * CGFloat(max(1, items.count)) + 4, height: 22)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let a = hoverArea { removeTrackingArea(a) }
        let a = NSTrackingArea(rect: .zero,
                               options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(a)
        hoverArea = a
        window?.acceptsMouseMovedEvents = true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func mouseMoved(with event: NSEvent) {
        hoverIndex = index(at: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) { hoverIndex = nil }

    /// 只给离屏截图核对悬停效果
    func previewHover(_ i: Int?) { hoverIndex = i }

    private func index(at p: NSPoint) -> Int? {
        guard !items.isEmpty, bounds.contains(p) else { return nil }
        let w = (bounds.width - 4) / CGFloat(items.count)
        let i = Int((p.x - 2) / w)
        return (i >= 0 && i < items.count) ? i : nil
    }

    override func draw(_ dirtyRect: NSRect) {
        Palette.segBg.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
        guard !items.isEmpty else { return }

        let w = (bounds.width - 4) / CGFloat(items.count)

        // 悬停的那一格先铺一层浅底，选中的格子再盖上去
        if let h = hoverIndex, h != selectedIndex {
            Palette.pill.withAlphaComponent(0.5).setFill()
            NSBezierPath(roundedRect: NSRect(x: 2 + CGFloat(h) * w, y: 2,
                                             width: w, height: bounds.height - 4),
                         xRadius: 4.5, yRadius: 4.5).fill()
        }

        let sel = NSRect(x: 2 + CGFloat(selectedIndex) * w, y: 2, width: w, height: bounds.height - 4)
        Palette.pill.setFill()
        NSBezierPath(roundedRect: sel, xRadius: 4.5, yRadius: 4.5).fill()

        for (i, t) in items.enumerated() {
            let selected = i == selectedIndex
            drawText(t,
                     in: NSRect(x: 2 + CGFloat(i) * w, y: (bounds.height - 13) / 2, width: w, height: 13),
                     size: 10.5,
                     weight: selected ? .medium : .regular,
                     color: selected ? .labelColor : (hoverIndex == i ? .labelColor : .secondaryLabelColor),
                     align: .center)
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard !items.isEmpty else { return }
        let p = convert(event.locationInWindow, from: nil)
        let w = (bounds.width - 4) / CGFloat(items.count)
        let i = Int((p.x - 2) / w)
        guard i >= 0, i < items.count, i != selectedIndex else { return }
        selectedIndex = i
        onSelect?(i)
    }
}

// MARK: - 进度条

final class MeterBarView: NSView {
    var progress: CGFloat = 0 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.height / 2
        Palette.track.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: r, yRadius: r).fill()

        let p = max(0, min(1, progress))
        guard p > 0.001 else { return }
        let w = max(bounds.height, bounds.width * p)
        Palette.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: w, height: bounds.height),
                     xRadius: r, yRadius: r).fill()
    }
}

// MARK: - 趋势图

final class TrendChartView: NSView {
    var data: [DailyStat] = [] { didSet { needsDisplay = true } }
    var labelEvery: Int = 1

    private func niceMax(_ v: Double) -> Double {
        guard v > 0.0001 else { return 1 }
        let mag = pow(10, floor(log10(v)))
        let n = v / mag
        let step: Double = n <= 1 ? 1 : (n <= 2 ? 2 : (n <= 2.5 ? 2.5 : (n <= 5 ? 5 : 10)))
        return step * mag
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        bounds.fill()

        let axisW: CGFloat = 36
        let bottomH: CGFloat = 16
        let plot = NSRect(x: 2, y: bottomH, width: max(1, bounds.width - axisW - 4),
                          height: max(1, bounds.height - bottomH - 4))
        let maxV = niceMax(data.map { $0.spent }.max() ?? 0)

        // 横向网格 + 右侧刻度
        let steps = 4
        for i in 0...steps {
            let ratio = CGFloat(i) / CGFloat(steps)
            let yy = plot.minY + plot.height * ratio
            let path = NSBezierPath()
            path.move(to: NSPoint(x: plot.minX, y: yy))
            path.line(to: NSPoint(x: plot.maxX, y: yy))
            path.lineWidth = 1
            Palette.border.withAlphaComponent(i == 0 ? 0.9 : 0.55).setStroke()
            path.stroke()

            let v = maxV * Double(i) / Double(steps)
            drawText(fmtCompact(v),
                     in: NSRect(x: plot.maxX + 6, y: yy - 5, width: axisW - 8, height: 11),
                     size: 9, color: .tertiaryLabelColor, align: .right, mono: true)
        }

        guard !data.isEmpty else { return }

        let n = data.count
        let slot = plot.width / CGFloat(n)
        let barW = max(4, min(slot * 0.46, 24))
        let every = max(1, labelEvery)

        for (i, d) in data.enumerated() {
            let x = plot.minX + CGFloat(i) * slot + (slot - barW) / 2
            let ratio = CGFloat(d.spent / maxV)
            let h = max(ratio * plot.height, d.spent > 0 ? 2 : 0)
            let rect = NSRect(x: x, y: plot.minY, width: barW, height: h)
            let path = NSBezierPath(roundedRect: rect, xRadius: 2.5, yRadius: 2.5)
            let isLast = i == n - 1
            Palette.accent.withAlphaComponent(isLast ? 1.0 : 0.38).setFill()
            path.fill()

            let showX = (n - 1 - i) % every == 0
            if showX {
                let cx = plot.minX + CGFloat(i) * slot + slot / 2
                drawText(String(d.key.suffix(5)),
                         in: NSRect(x: cx - 20, y: 1, width: 40, height: 12),
                         size: 9, color: .tertiaryLabelColor, align: .center, mono: true)
            }
        }
    }
}

// MARK: - 明细卡片

final class DetailCardView: CardView, NSSearchFieldDelegate {
    static var isEditing = false
    var onChange: ((Int, Int, String) -> Void)?

    private var sessions: [SessionStat] = []
    private var records: [UsageRecord] = []
    private var mode = 0
    private var sort = 0
    private var query = ""

    private let search = NSSearchField()
    private let sortBtn = HoverButton(frame: .zero)
    private let seg = SegmentedControl()
    private var dynamicViews: [NSView] = []

    private let pad: CGFloat = 14
    private let rowH: CGFloat = 36
    private let maxRows = 4

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        buildBase()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func buildBase() {
        search.placeholderString = "搜索会话"
        search.font = NSFont.systemFont(ofSize: 10.5)
        search.controlSize = .small
        search.sendsWholeSearchString = true
        search.target = self
        search.action = #selector(searchChanged)
        search.focusRingType = .none
        search.delegate = self
        addSubview(search)

        sortBtn.isBordered = false
        sortBtn.titleFont = .systemFont(ofSize: 10.5)
        sortBtn.normalTitleColor = .secondaryLabelColor
        sortBtn.hoverTitleColor = Palette.accent
        sortBtn.normalTint = .tertiaryLabelColor
        sortBtn.hoverTint = Palette.accent
        sortBtn.dimsWhenPressed = false      // 它弹菜单，按下时窗口失焦，变暗反而怪
        sortBtn.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: nil)
        sortBtn.imagePosition = .imageTrailing
        sortBtn.imageHugsTitle = true
        sortBtn.alignment = .right
        sortBtn.contentTintColor = .tertiaryLabelColor
        sortBtn.imageScaling = .scaleProportionallyDown
        sortBtn.target = self
        sortBtn.action = #selector(showSortMenu)
        addSubview(sortBtn)
        updateSortTitle()

        seg.items = ["会话", "明细"]
        seg.itemWidth = 40
        seg.onSelect = { [weak self] i in
            guard let self = self else { return }
            self.mode = i
            self.sortBtn.isHidden = (i == 1)
            self.emit()
            self.rebuildRows()
        }
        seg.isHidden = true   // 分段放在区块标题行，由外部布局
        addSubview(seg)
    }

    func configure(sessions: [SessionStat], records: [UsageRecord],
                   mode: Int, sort: Int, query: String) {
        self.sessions = sessions
        self.records = records
        self.mode = mode
        self.sort = sort
        self.query = query
        search.stringValue = query
        seg.selectedIndex = mode
        sortBtn.isHidden = (mode == 1)
        updateSortTitle()
        layoutChrome()
        rebuildRows()
    }

    private func layoutChrome() {
        search.frame = NSRect(x: pad, y: 12, width: 256, height: 24)
        sortBtn.frame = NSRect(x: bounds.width - pad - 96, y: 12, width: 96, height: 24)
        seg.frame = NSRect(x: 0, y: 0, width: 0, height: 0)
    }

    override func layout() {
        super.layout()
        layoutChrome()
    }

    func controlTextDidBeginEditing(_ obj: Notification) {
        DetailCardView.isEditing = true
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        DetailCardView.isEditing = false
    }

    @objc private func searchChanged() {
        query = search.stringValue
        emit()
        rebuildRows()
    }

    private func updateSortTitle() {
        let titles = ["消耗", "最近", "次数"]
        let t = titles[min(sort, 2)]
        sortBtn.attributedTitle = NSAttributedString(string: t, attributes: [
            .font: NSFont.systemFont(ofSize: 10.5),
            .foregroundColor: NSColor.secondaryLabelColor
        ])
    }

    @objc private func showSortMenu() {
        let titles = ["消耗", "最近", "次数"]
        let menu = NSMenu()
        for (i, t) in titles.enumerated() {
            let item = NSMenuItem(title: t, action: #selector(pickSort(_:)), keyEquivalent: "")
            item.tag = i
            item.target = self
            item.state = i == sort ? .on : .off
            menu.addItem(item)
        }
        menu.popUp(positioning: nil,
                   at: NSPoint(x: 0, y: sortBtn.bounds.height + 2),
                   in: sortBtn)
    }

    @objc private func pickSort(_ sender: NSMenuItem) {
        sort = sender.tag
        updateSortTitle()
        emit()
        rebuildRows()
    }

    private func emit() { onChange?(mode, sort, query) }

    private func rebuildRows() {
        dynamicViews.forEach { $0.removeFromSuperview() }
        dynamicViews.removeAll()

        let w = bounds.width
        guard w > 0 else { return }
        let innerW = w - pad * 2

        // 列位置
        let totalW: CGFloat = 80
        let countW: CGFloat = 48
        let avgW: CGFloat = 60
        let timeW: CGFloat = 86

        var totalX: CGFloat = 0
        var countX: CGFloat = 0
        var avgX: CGFloat = 0
        var timeX: CGFloat = 0
        if mode == 0 {
            avgX = w - pad - avgW
            countX = avgX - countW
            totalX = countX - totalW
        } else {
            timeX = w - pad - timeW
            totalX = timeX - totalW
        }
        let textW = totalX - (pad + 24) - 8

        // 表头
        let headerY: CGFloat = 50
        var headers: [(String, CGFloat, CGFloat, NSTextAlignment)] = [
            ("会话", pad + 24, textW, .left),
            ("总量", totalX, totalW, .right)
        ]
        if mode == 0 {
            headers.append(("次数", countX, countW, .right))
            headers.append(("平均", avgX, avgW, .right))
        } else {
            headers.append(("时间", timeX, timeW, .right))
        }
        for (t, x, cw, al) in headers {
            let l = makeLabel(t, size: 10, color: .tertiaryLabelColor)
            l.alignment = al
            l.frame = NSRect(x: x, y: headerY, width: cw, height: 12)
            addSubview(l)
            dynamicViews.append(l)
        }

        // 数据行
        var items: [(title: String, subtitle: String, total: String, second: String, third: String)] = []

        if mode == 0 {
            var list = sessions
            if !query.isEmpty {
                list = list.filter { $0.title.localizedCaseInsensitiveContains(query) }
            }
            switch sort {
            case 1: list.sort { $0.last > $1.last }
            case 2: list.sort { $0.count > $1.count }
            default: break
            }
            let df = DateFormatter()
            df.dateFormat = "MM-dd"
            for s in list.prefix(maxRows) {
                let avg = s.count > 0 ? s.spent / Double(s.count) : 0
                items.append((s.title,
                              "\(s.count) 次请求 · 最近 \(df.string(from: s.last))",
                              fmtFixed(s.spent, decimals: 2),
                              "\(s.count)",
                              fmtFixed(avg, decimals: 2)))
            }
        } else {
            var list = records.sorted { $0.date > $1.date }
            if !query.isEmpty {
                list = list.filter { $0.title.localizedCaseInsensitiveContains(query) }
            }
            let df = DateFormatter()
            df.dateFormat = "MM-dd HH:mm"
            for r in list.prefix(maxRows) {
                items.append((r.title, "单次请求", fmtFixed(r.credit, decimals: 2), "", df.string(from: r.date)))
            }
        }

        let rowsY: CGFloat = 68
        if items.isEmpty {
            let l = makeLabel("暂无记录", size: 10.5, color: .tertiaryLabelColor)
            l.alignment = .center
            l.frame = NSRect(x: pad, y: rowsY + 20, width: innerW, height: 16)
            addSubview(l)
            dynamicViews.append(l)
            return
        }

        for (i, item) in items.enumerated() {
            let ry = rowsY + CGFloat(i) * rowH

            let sep = NSBox(frame: NSRect(x: pad, y: ry, width: innerW, height: 1))
            sep.boxType = .separator
            addSubview(sep)
            dynamicViews.append(sep)

            let icon = symbolView("bubble.left", size: 9.5)
            icon.frame = NSRect(x: pad + 2, y: ry + 11, width: 13, height: 13)
            addSubview(icon)
            dynamicViews.append(icon)

            let title = makeLabel(item.title, size: 11.5, weight: .medium, color: .labelColor)
            title.frame = NSRect(x: pad + 24, y: ry + 5, width: max(20, textW), height: 15)
            addSubview(title)
            dynamicViews.append(title)

            let sub = makeLabel(item.subtitle, size: 9.5, color: .tertiaryLabelColor)
            sub.frame = NSRect(x: pad + 24, y: ry + 21, width: max(20, textW), height: 12)
            addSubview(sub)
            dynamicViews.append(sub)

            let total = makeLabel(item.total, size: 11.5, weight: .medium, color: .labelColor)
            total.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
            total.alignment = .right
            total.frame = NSRect(x: totalX, y: ry + 11, width: totalW, height: 15)
            addSubview(total)
            dynamicViews.append(total)

            if mode == 0 {
                let cnt = makeLabel(item.second, size: 10.5, color: .secondaryLabelColor)
                cnt.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
                cnt.alignment = .right
                cnt.frame = NSRect(x: countX, y: ry + 11, width: countW, height: 15)
                addSubview(cnt)
                dynamicViews.append(cnt)

                let avg = makeLabel(item.third, size: 10.5, color: .secondaryLabelColor)
                avg.font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular)
                avg.alignment = .right
                avg.frame = NSRect(x: avgX, y: ry + 11, width: avgW, height: 15)
                addSubview(avg)
                dynamicViews.append(avg)
            } else {
                let t = makeLabel(item.third, size: 10, color: .tertiaryLabelColor)
                t.font = NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
                t.alignment = .right
                t.frame = NSRect(x: timeX, y: ry + 11, width: timeW, height: 15)
                addSubview(t)
                dynamicViews.append(t)
            }
        }
    }
}

// MARK: - 弹出面板

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = Palette.canvas.cgColor
        layer?.borderWidth = 0.5
        layer?.borderColor = Palette.border.cgColor
    }
}

// MARK: - 自绘悬浮面板
//
// 不用 NSPopover：它会把自己的 chrome（毛玻璃底 + 箭头）铺成 526×686 的框，
// 而内容视图另算一套坐标，两者一旦错位就会在顶部/右侧露出半透明窄条。
// 这里用无边框 NSPanel，圆角、底色、阴影全部自己控制，不存在隐藏边距。

final class CardPanelWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class CardPanel {
    let window: CardPanelWindow
    private let content: PopoverViewController
    /// 与菜单栏的间距
    private let gap: CGFloat = 6
    private let margin: CGFloat = 10
    private var anchorRect: NSRect = .zero
    var onClose: (() -> Void)?
    /// 每次布局都重新问一次状态项位置：标题变长变短时面板要跟着走
    var anchorProvider: (() -> NSRect?)?

    var isShown: Bool { window.isVisible }

    init(content: PopoverViewController) {
        self.content = content
        let size = content.view.frame.size
        window = CardPanelWindow(contentRect: NSRect(origin: .zero, size: size),
                                 styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        window.isFloatingPanel = true
        // 层级必须低于系统截图（Cmd+Shift+4）的遮罩层：
        // 截图工具会先冻结整屏成一张图再盖一层遮罩，如果面板层级更高，
        // 就会被「冻结图里的自己 + 浮在最上面的自己」盖成两层错位。
        // .floating(3) 高于普通窗口，又远低于截图遮罩，能正常被截进去。
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary, .ignoresCycle]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .utilityWindow
        window.contentViewController = content

        content.view.wantsLayer = true
        guard let card = content.view.layer else { return }
        card.cornerRadius = 13
        card.cornerCurve = .continuous
        card.masksToBounds = true
    }

    func show(anchor: NSRect) {
        anchorRect = anchor
        place(keepTop: false)
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        guard window.isVisible else { return }
        window.orderOut(nil)
        onClose?()
    }

    /// 内容高度会随数据变化，重新对齐（顶边不动，水平方向跟随状态项）
    func syncLayout() {
        guard window.isVisible else { return }
        place(keepTop: true)
    }

    private func place(keepTop: Bool) {
        if let fresh = anchorProvider?() { anchorRect = fresh }
        let oldTop = window.frame.maxY
        let size = content.view.frame.size
        let w = max(240, size.width), h = max(120, size.height)

        let screen = NSScreen.screens.first { $0.frame.intersects(anchorRect) } ?? NSScreen.main
        let vis = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var x = anchorRect.midX - w / 2
        x = min(max(x, vis.minX + margin), vis.maxX - w - margin)

        var top = keepTop && window.isVisible ? oldTop : anchorRect.minY - gap
        if top > vis.maxY { top = vis.maxY }
        if top - h < vis.minY + margin { top = min(vis.maxY, vis.minY + margin + h) }

        window.setFrame(NSRect(x: x.rounded(), y: (top - h).rounded(), width: w, height: h), display: true)
        window.invalidateShadow()
    }
}

final class PopoverViewController: NSViewController {
    var onRefresh: (() -> Void)?
    var onSettings: (() -> Void)?
    var onCalibrate: (() -> Void)?
    var onLogin: (() -> Void)?
    var onAutoRefreshChange: ((Bool) -> Void)?
    /// 点签到卡片时触发，由 AppDelegate 去调签到接口
    var onCheckin: (() -> Void)?

    private let W: CGFloat = 500
    private let P: CGFloat = 20
    private var cw: CGFloat { W - P * 2 }

    private var chartRange = 0          // 0=7天 1=30天 2=全部
    private var detailMode = 0
    private var detailSort = 0
    private var detailQuery = ""
    /// 签到请求在飞：卡片显示「签到中」并暂时不可再点
    private var checkinInFlight = false
    /// 刚签到成功拿到的积分，在卡片上停留几秒再消失
    private var claimedCredits: Int?

    override func loadView() {
        self.view = FlippedView(frame: NSRect(x: 0, y: 0, width: W, height: 660))
    }

    func render(_ s: Snapshot) {
        // 正在输入搜索词时不重建，避免打断输入
        if DetailCardView.isEditing { return }

        let root = view
        root.subviews.forEach { $0.removeFromSuperview() }
        root.wantsLayer = true
        root.needsDisplay = true

        var y: CGFloat = 16

        func text(_ str: String, _ size: CGFloat,
                  _ weight: NSFont.Weight = .regular,
                  _ color: NSColor = .labelColor,
                  _ align: NSTextAlignment = .left,
                  x: CGFloat? = nil, w: CGFloat? = nil, h: CGFloat,
                  mono: Bool = false) {
            let l = makeLabel(str, size: size, weight: weight, color: color)
            l.alignment = align
            if mono { l.font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight) }
            l.frame = NSRect(x: x ?? P, y: y, width: w ?? cw, height: h)
            root.addSubview(l)
        }

        func linkButton(_ title: String, _ action: Selector, width: CGFloat) -> NSButton {
            let b = HoverButton(frame: NSRect(x: 0, y: 0, width: width, height: 16))
            b.title = title
            b.titleFont = .systemFont(ofSize: 10.5)
            b.normalTitleColor = .secondaryLabelColor
            b.hoverTitleColor = Palette.accent
            b.target = self
            b.action = action
            b.toolTip = nil
            return b
        }

        // MARK: 顶栏
        let df = DateFormatter()
        df.dateFormat = "HH:mm"

        let title = makeLabel("用量概览", size: 16, weight: .semibold)
        title.frame = NSRect(x: P, y: y + 1, width: 150, height: 22)
        root.addSubview(title)

        let refreshBtn = HoverButton(frame: NSRect(x: 0, y: 0, width: 20, height: 20))
        refreshBtn.image = NSImage(systemSymbolName: "arrow.clockwise",
                                   accessibilityDescription: "刷新") ??
                           NSImage(size: NSSize(width: 14, height: 14))
        refreshBtn.target = self
        refreshBtn.action = #selector(doRefresh)
        refreshBtn.normalTint = .secondaryLabelColor
        refreshBtn.hoverTint = Palette.accent
        refreshBtn.imageScaling = .scaleProportionallyDown
        // SF Symbol 图像自带左右留白，按 frame 对齐会让图标看起来比卡片右边缘缩进 3pt；
        // 往右推 3pt，让图标的墨迹和底栏「设置」的右边缘落在同一列
        refreshBtn.frame = NSRect(x: W - P - 16, y: y + 3, width: 20, height: 20)
        root.addSubview(refreshBtn)

        let sw = NSSwitch(frame: NSRect(x: W - P - 20 - 10 - 30, y: y + 5, width: 30, height: 16))
        sw.controlSize = .mini
        sw.state = Prefs.shared.autoRefresh ? .on : .off
        sw.target = self
        sw.action = #selector(autoRefreshToggled(_:))
        root.addSubview(sw)

        let autoLabel = makeLabel("自动刷新", size: 10, color: .secondaryLabelColor)
        autoLabel.alignment = .right
        autoLabel.frame = NSRect(x: sw.frame.minX - 5 - 48, y: y + 7, width: 48, height: 13)
        root.addSubview(autoLabel)

        let divider = NSBox(frame: NSRect(x: 0, y: y + 28, width: W, height: 1))
        divider.boxType = .separator
        root.addSubview(divider)

        y += 28
        y += 14

        func sectionHeader(_ name: String, segItems: [String]? = nil, segWidth: CGFloat = 44,
                           segIndex: Int = 0, segAction: Selector? = nil) {
            let l = makeLabel(name, size: 13, weight: .semibold)
            l.frame = NSRect(x: P, y: y, width: 220, height: 19)
            root.addSubview(l)

            if let items = segItems, let act = segAction {
                let seg = SegmentedControl(frame: NSRect(x: W - P - (segWidth * CGFloat(items.count) + 4),
                                                         y: y - 4, width: segWidth * CGFloat(items.count) + 4,
                                                         height: 23))
                seg.items = items
                seg.itemWidth = segWidth
                seg.selectedIndex = segIndex
                seg.onSelect = { [weak self] i in
                    _ = self?.perform(act, with: NSNumber(value: i))
                }
                root.addSubview(seg)
            }
            y += 28
        }

        // MARK: 额度卡片
        sectionHeader("订阅额度")

        let cardW = (cw - 14) / 2
        let cardH: CGFloat = 108

        func quotaCard(x: CGFloat, icon: String, name: String,
                       value: String, caption: String,
                       gauge: CGFloat?, left: String, right: String,
                       valueColor: NSColor = .labelColor) {
            let card = CardView(frame: NSRect(x: x, y: y, width: cardW, height: cardH))
            root.addSubview(card)

            let ic = symbolView(icon, size: 10)
            ic.frame = NSRect(x: 15, y: 15, width: 12, height: 12)
            card.addSubview(ic)

            let nl = makeLabel(name, size: 11, color: .secondaryLabelColor)
            nl.frame = NSRect(x: 34, y: 13, width: cardW - 50, height: 15)
            card.addSubview(nl)

            let vl = makeLabel(value, size: 25, weight: .semibold, color: valueColor)
            vl.font = NSFont.monospacedDigitSystemFont(ofSize: 25, weight: .semibold)
            let vw = measureText(value, size: 25, weight: .semibold, mono: true)
            vl.lineBreakMode = .byClipping
            vl.cell?.truncatesLastVisibleLine = false
            vl.frame = NSRect(x: 15, y: 30, width: min(vw + 14, cardW - 52), height: 33)
            card.addSubview(vl)

            let cl = makeLabel(caption, size: 10, color: .tertiaryLabelColor)
            let cx = min(15 + vw + 5, cardW - 46)
            cl.frame = NSRect(x: cx, y: 46, width: cardW - cx - 12, height: 14)
            card.addSubview(cl)

            if let g = gauge {
                let bar = MeterBarView(frame: NSRect(x: 15, y: 73, width: cardW - 30, height: 5))
                bar.progress = g
                card.addSubview(bar)
            }

            let bl = makeLabel(left, size: 9.5, color: .tertiaryLabelColor)
            bl.frame = NSRect(x: 15, y: 87, width: (cardW - 30) * 0.58, height: 13)
            card.addSubview(bl)

            let br = makeLabel(right, size: 9.5, color: .tertiaryLabelColor)
            br.alignment = .right
            br.font = NSFont.monospacedDigitSystemFont(ofSize: 9.5, weight: .regular)
            br.frame = NSRect(x: 15 + (cardW - 30) * 0.54, y: 87, width: (cardW - 30) * 0.46, height: 13)
            card.addSubview(br)
        }

        // 卡片 1：余额
        let total = s.totalQuota
        let hasTotal = (total ?? 0) > 0 && s.balance != nil
        let pct = hasTotal ? max(0, min(1, (s.balance ?? 0) / (total ?? 1))) : nil
        let balValue: String = hasTotal
            ? "\(Int((pct ?? 0) * 100))%"
            : (s.balance.map { fmtNum($0, decimals: 0) } ?? "--")
        let balCaption = hasTotal ? "剩余" : "积分"
        let balLeft: String
        if let t = total, hasTotal {
            balLeft = "总量 \(fmtNum(t, decimals: 0))"
        } else if s.balance != nil {
            balLeft = "已用 \(fmtNum(max(0, s.totalSpent), decimals: 0))"
        } else {
            balLeft = s.remoteError == "未登录" ? "未登录" : "未校准"
        }
        // 到期天数已由卡片下方那行「最近到期」说明，这里只标数据是实时还是估算，避免两处重复
        let balRight = s.balanceIsLive ? "实时" : (s.balance != nil ? "估算" : "--")
        quotaCard(x: P, icon: "creditcard", name: "积分余额",
                  value: balValue, caption: balCaption,
                  gauge: pct.map { CGFloat($0) },
                  left: balLeft, right: balRight,
                  valueColor: (s.balance ?? 1) <= Prefs.shared.lowBalance && s.balance != nil
                      ? .systemRed : .labelColor)

        // 卡片 2：今日消耗
        let last7 = s.days.suffix(7)
        let peak = max(last7.map { $0.spent }.max() ?? 0, s.todaySpent, 0.001)
        let todayRatio = CGFloat(min(1, s.todaySpent / peak))
        let dayAvg = last7.isEmpty ? 0 : last7.reduce(0) { $0 + $1.spent } / Double(last7.count)
        quotaCard(x: P + cardW + 14, icon: "chart.bar", name: "今日消耗",
                  value: "-" + fmtNum(s.todaySpent, decimals: 1), caption: "积分",
                  gauge: todayRatio,
                  left: "\(s.sessionCountToday) 个会话",
                  right: "日均 \(fmtNum(dayAvg, decimals: 1))",
                  valueColor: Palette.accent)

        y += cardH
        y += 12

        // 最近到期的那笔积分。必须按批次算：签到给的 100 分各自成批、30 天有效，
        // 所以「总余额的到期日」和「下一笔过期的是哪天、多少分」不是同一个概念。
        if let expAt = s.expiringDate, let expCredit = s.expiringCredits {
            let ic = symbolView("hourglass", size: 9)
            ic.frame = NSRect(x: P, y: y + 1, width: 10, height: 10)
            root.addSubview(ic)

            let df = DateFormatter()
            df.locale = Locale(identifier: "zh_CN")
            df.dateFormat = "M月d日 HH:mm"

            let days = Calendar.current.dateComponents(
                [.day], from: startOfDay(Date()), to: startOfDay(expAt)).day ?? 0
            let text = "最近到期 \(fmtNum(expCredit, decimals: 1)) 积分 · \(df.string(from: expAt))"
            let tl = makeLabel(text, size: 9.5, color: .secondaryLabelColor)
            tl.frame = NSRect(x: P + 15, y: y, width: W - P - 15 - 86, height: 13)
            root.addSubview(tl)

            let bl = makeLabel(days <= 0 ? "今天到期" : "\(days) 天后",
                               size: 9.5, weight: .medium,
                               color: days <= 7 ? .systemOrange : Palette.gain)
            bl.alignment = .right
            bl.frame = NSRect(x: W - P - 84, y: y, width: 84, height: 13)
            root.addSubview(bl)

            y += 18
            y += 10
        } else {
            y += 4
        }

        // MARK: 每日签到
        let ckHeaderY = y
        sectionHeader("每日签到")

        let checkinCard = TapCardView(frame: NSRect(x: P, y: y, width: cw, height: 88))
        checkinCard.interactive = (s.checkin?.todayCheckedIn == false) && !checkinInFlight
        checkinCard.onTap = { [weak self] in self?.onCheckin?() }
        root.addSubview(checkinCard)

        let colW = (cw - 30) / 4

        func statCell(x: CGFloat, value: String, unit: String, label: String,
                      color: NSColor, size: CGFloat,
                      labelColor: NSColor = .secondaryLabelColor) {
            let vl = makeLabel(value, size: size, weight: .semibold, color: color)
            vl.font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
            let vw = measureText(value, size: size, weight: .semibold, mono: true)
            vl.lineBreakMode = .byClipping
            vl.cell?.truncatesLastVisibleLine = false
            let vh = size + 6
            vl.frame = NSRect(x: x, y: 13, width: min(vw + 10, colW - 22), height: vh)
            checkinCard.addSubview(vl)

            if !unit.isEmpty {
                // 小字贴数字的视觉底部，放 y=13 的中线会被看成上标
                let ul = makeLabel(unit, size: 10, color: .tertiaryLabelColor)
                ul.frame = NSRect(x: x + vw + 2, y: 13 + vh - 15, width: 26, height: 13)
                checkinCard.addSubview(ul)
            }

            let ll = makeLabel(label, size: 10, color: labelColor)
            ll.frame = NSRect(x: x, y: 43, width: colW - 10, height: 14)
            checkinCard.addSubview(ll)
        }

        if let ck = s.checkin {
            // 右上角：活动剩余天数（跟随 section 标题行，不占卡片空间）
            let rightText: String
            if let dl = ck.daysLeft {
                rightText = dl > 0 ? "活动剩 \(dl) 天" : "活动已结束"
            } else {
                rightText = ck.active ? "进行中" : "已结束"
            }
            let rl = makeLabel(rightText, size: 10, color: .tertiaryLabelColor)
            rl.alignment = .right
            rl.frame = NSRect(x: W - P - 140, y: ckHeaderY + 3, width: 140, height: 14)
            root.addSubview(rl)

            let leftDays = ck.daysLeft.map { max(0, $0) }

            // 第一列兼作签到入口：未签到时整张卡可点
            let firstValue: String
            let firstLabel: String
            let firstColor: NSColor
            let firstLabelColor: NSColor
            if checkinInFlight {
                firstValue = "签到中"
                firstLabel = "正在提交"
                firstColor = .secondaryLabelColor
                firstLabelColor = .tertiaryLabelColor
            } else if ck.todayCheckedIn {
                firstValue = "已签到"
                firstLabel = claimedCredits.map { "今日 +\($0) 积分" } ?? "今日签到"
                firstColor = Palette.accent
                firstLabelColor = claimedCredits == nil ? .secondaryLabelColor : Palette.accent
            } else {
                firstValue = "未签到"
                firstLabel = "点此签到"
                firstColor = .systemOrange
                firstLabelColor = Palette.accent
            }

            // 中文字形占满 em 框，同样的字号看起来比数字重，所以单独降到 19
            let cells: [(String, String, String, NSColor, CGFloat, NSColor)] = [
                (firstValue, "", firstLabel, firstColor, 19, firstLabelColor),
                (leftDays.map { "\($0)" } ?? "--", "天", "活动剩余", .labelColor, 21, .secondaryLabelColor),
                ("\(ck.totalDays)", "天", "累计签到", .labelColor, 21, .secondaryLabelColor),
                (fmtNum(Double(ck.totalCredits), decimals: 0), "积分", "累计获得",
                 Palette.gain, 21, .secondaryLabelColor),
            ]
            for (i, c) in cells.enumerated() {
                let x = 15 + colW * CGFloat(i)
                statCell(x: x, value: c.0, unit: c.1, label: c.2, color: c.3, size: c.4,
                         labelColor: c.5)
                if i > 0 {
                    let sep = NSView(frame: NSRect(x: x - 11, y: 14, width: 1, height: 42))
                    sep.wantsLayer = true
                    sep.layer?.backgroundColor = Palette.border.cgColor
                    checkinCard.addSubview(sep)
                }
            }

            // 底部备注：连续天数 + 每日奖励 + 活动名
            var notes: [String] = []
            if ck.streakDays > 0 { notes.append("连续 \(ck.streakDays) 天") }
            if ck.dailyCredit > 0 { notes.append("每日 \(ck.dailyCredit) 积分") }
            if !ck.themeName.isEmpty { notes.append(ck.themeName) }
            if !notes.isEmpty {
                let nl = makeLabel(notes.joined(separator: " · "), size: 9.5, color: .tertiaryLabelColor)
                nl.frame = NSRect(x: 15, y: 64, width: cw - 30, height: 13)
                checkinCard.addSubview(nl)
            }
        } else {
            let msg: String
            if s.remoteError == "未登录" {
                msg = "登录后显示签到数据"
            } else if let e = CheckinClient.shared.lastError, e != "未登录" {
                msg = "签到数据读取失败：\(e)"
            } else {
                msg = "签到数据暂不可用"
            }
            let l = makeLabel(msg, size: 11, color: .tertiaryLabelColor)
            l.frame = NSRect(x: 15, y: 36, width: cw - 30, height: 16)
            checkinCard.addSubview(l)
        }

        y += 88
        y += 16

        // MARK: 每日消耗
        sectionHeader("每日消耗", segItems: ["7 天", "30 天", "全部"], segWidth: 44,
                      segIndex: chartRange, segAction: #selector(chartRangeChanged(_:)))

        let chartCard = CardView(frame: NSRect(x: P, y: y, width: cw, height: 186))
        root.addSubview(chartCard)

        let rangeDays: [DailyStat]
        switch chartRange {
        case 1: rangeDays = Array(s.days.suffix(30))
        case 2: rangeDays = s.days
        default: rangeDays = Array(s.days.suffix(7))
        }
        let rangeTotal = rangeDays.reduce(0) { $0 + $1.spent }

        let totalStr = fmtNum(rangeTotal, decimals: 1)
        let totalLabel = makeLabel(totalStr, size: 25, weight: .semibold)
        totalLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 25, weight: .semibold)
        let tw = measureText(totalStr, size: 25, weight: .semibold, mono: true)
        totalLabel.lineBreakMode = .byClipping
        totalLabel.cell?.truncatesLastVisibleLine = false
        totalLabel.frame = NSRect(x: 15, y: 12, width: tw + 14, height: 32)
        chartCard.addSubview(totalLabel)

        let unit = makeLabel("积分", size: 10, color: .tertiaryLabelColor)
        unit.frame = NSRect(x: 21 + tw, y: 27, width: 30, height: 14)
        chartCard.addSubview(unit)

        let sub = makeLabel("今日 -\(fmtNum(s.todaySpent, decimals: 1)) · \(s.records.count) 次累计请求",
                            size: 9.5, color: .tertiaryLabelColor)
        sub.frame = NSRect(x: 15, y: 48, width: 280, height: 12)
        chartCard.addSubview(sub)

        if let first = rangeDays.first, let last = rangeDays.last {
            let f = DateFormatter()
            f.dateFormat = "MM/dd"
            let rangeLabel = makeLabel("\(f.string(from: first.date)) – \(f.string(from: last.date))",
                                       size: 9.5, color: .tertiaryLabelColor)
            rangeLabel.alignment = .right
            rangeLabel.frame = NSRect(x: cw - 15 - 130, y: 19, width: 130, height: 13)
            chartCard.addSubview(rangeLabel)
        }

        let chart = TrendChartView(frame: NSRect(x: 15, y: 64, width: cw - 30, height: 110))
        chart.data = rangeDays
        chart.labelEvery = chartRange == 1 ? 5 : (chartRange == 2 ? max(1, rangeDays.count / 6) : 1)
        chartCard.addSubview(chart)

        y += 186
        y += 16

        // MARK: 用量明细
        sectionHeader("用量明细", segItems: ["会话", "明细"], segWidth: 40,
                      segIndex: detailMode, segAction: #selector(detailModeChanged(_:)))

        let detail = DetailCardView(frame: NSRect(x: P, y: y, width: cw, height: 218))
        detail.onChange = { [weak self] m, so, q in
            self?.detailMode = m
            self?.detailSort = so
            self?.detailQuery = q
        }
        root.addSubview(detail)
        detail.configure(sessions: s.sessions, records: s.records,
                         mode: detailMode, sort: detailSort, query: detailQuery)

        y += 218
        y += 12

        // MARK: 底栏
        let status: String
        if s.balanceIsLive {
            status = "实时数据 · 更新于 \(df.string(from: s.updatedAt))"
        } else if let err = s.remoteError, err != "未登录" {
            status = "实时接口：\(err)"
        } else {
            status = "估算数据 · 登录后自动读取实时余额"
        }
        let sl = makeLabel(status, size: 9.5, color: .tertiaryLabelColor)
        sl.frame = NSRect(x: P + 13, y: y + 1, width: 320, height: 14)
        root.addSubview(sl)

        // NSTextField 的文字不在 frame 的几何中心，重心比 midY 低约 1.5pt（单行小字号更明显），
        // 圆点按文字的视觉中心摆，别直接用 frame.midY，否则会低半个像素级
        let dotSize: CGFloat = 6
        let textCenterY = sl.frame.midY - 1.5
        let dot = NSView(frame: NSRect(x: P, y: textCenterY - dotSize / 2,
                                       width: dotSize, height: dotSize))
        dot.wantsLayer = true
        dot.layer?.cornerRadius = dotSize / 2
        dot.layer?.backgroundColor = (s.balanceIsLive ? Palette.accent : NSColor.systemGray).cgColor
        root.addSubview(dot)

        // 右边三个链接按钮：按文字实际宽度排版并整体右对齐到 W-P。
        // 之前固定 32pt 宽、文字居中，最后一格右侧会多出约 5.5pt 空白，
        // 看上去比左边（圆点贴着 P）缩进一截，左右不对称。
        let linkGap: CGFloat = 14
        var linkRight = W - P
        let links: [(String, Selector)] = [
            ("设置", #selector(doSettings)),
            ("校准", #selector(doCalibrate)),
            (s.balanceIsLive ? "账号" : "登录", #selector(doLogin)),
        ]
        for (title, action) in links {
            let tw = ceil(measureText(title, size: 10.5)) + 1
            let b = linkButton(title, action, width: tw)
            b.frame = NSRect(x: linkRight - tw, y: y, width: tw, height: 16)
            root.addSubview(b)
            linkRight -= tw + linkGap
        }

        y += 20
        y += 12

        let h = ceil(y)
        root.frame = NSRect(x: 0, y: 0, width: W, height: h)
        preferredContentSize = NSSize(width: W, height: h)
    }

    func setCheckingIn(_ v: Bool) {
        guard checkinInFlight != v else { return }
        checkinInFlight = v
        if let s = AppDelegate.currentSnapshot { render(s) }
    }

    /// 签到成功后在卡片上停 4 秒，让人看见这次拿到了多少积分
    func showClaimed(credits: Int) {
        claimedCredits = credits
        if let s = AppDelegate.currentSnapshot { render(s) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self = self, self.claimedCredits != nil else { return }
            self.claimedCredits = nil
            if let s = AppDelegate.currentSnapshot { self.render(s) }
        }
    }

    @objc private func doRefresh() { onRefresh?() }
    @objc private func doSettings() { onSettings?() }
    @objc private func doCalibrate() { onCalibrate?() }
    @objc private func doLogin() { onLogin?() }

    @objc private func chartRangeChanged(_ sender: NSNumber) {
        chartRange = sender.intValue
        if let s = AppDelegate.currentSnapshot { render(s) } else { onRefresh?() }
    }

    @objc private func detailModeChanged(_ sender: NSNumber) {
        detailMode = sender.intValue
        if let s = AppDelegate.currentSnapshot { render(s) } else { onRefresh?() }
    }

    @objc private func autoRefreshToggled(_ sender: NSSwitch) {
        Prefs.shared.autoRefresh = (sender.state == .on)
        onAutoRefreshChange?(sender.state == .on)
    }
}

// MARK: - 设置窗口

final class SettingsWindowController: NSWindowController {
    var onChanged: (() -> Void)?
    var onLogin: (() -> Void)?

    private var accountLabel: NSTextField!

    private let balanceField = NSTextField(string: "")
    private let expireField = NSTextField(string: "")
    private let warnField = NSTextField(string: "")
    private let lowField = NSTextField(string: "")
    private let refreshField = NSTextField(string: "")
    private let modePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let notifyCheck = NSButton(checkboxWithTitle: "启用到期与余额提醒", target: nil, action: nil)

    convenience init() {
        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 400),
                           styleMask: [.titled, .closable],
                           backing: .buffered, defer: false)
        win.title = "PointsBar · 设置"
        self.init(window: win)
        build()
        load()
        refreshAccountState()
        win.center()
        win.isReleasedWhenClosed = false
    }

    private func build() {
        guard let win = window else { return }
        let grid = NSGridView()
        grid.rowSpacing = 10
        grid.columnSpacing = 10
        grid.translatesAutoresizingMaskIntoConstraints = false

        for f in [balanceField, expireField, warnField, lowField, refreshField] {
            f.translatesAutoresizingMaskIntoConstraints = false
            f.widthAnchor.constraint(equalToConstant: 140).isActive = true
        }

        modePopup.addItems(withTitles: ["积分余额", "今日消耗", "到期天数"])

        let hintBtn = NSButton(title: "填当前余额", target: self, action: #selector(fillCurrentBalance))
        hintBtn.bezelStyle = .inline
        hintBtn.controlSize = .small

        accountLabel = makeLabel("检测中…", size: 11, color: .secondaryLabelColor)
        let loginBtn = NSButton(title: "登录", target: self, action: #selector(doLogin))
        loginBtn.bezelStyle = .rounded
        loginBtn.controlSize = .small
        let logoutBtn = NSButton(title: "退出", target: self, action: #selector(doLogout))
        logoutBtn.bezelStyle = .rounded
        logoutBtn.controlSize = .small
        let accountRow = hRow([accountLabel, flexibleSpacer(), loginBtn, logoutBtn], spacing: 6)

        grid.addRow(with: [makeLabel("实时余额"), accountRow, NSView()])
        grid.addRow(with: [makeLabel("当前积分余额"), balanceField, hintBtn])
        grid.addRow(with: [makeLabel("积分到期日"), expireField,
                           makeLabel("格式 2026-12-31", size: 10, color: .tertiaryLabelColor)])
        grid.addRow(with: [makeLabel("到期预警（天）"), warnField, NSView()])
        grid.addRow(with: [makeLabel("余额偏低预警"), lowField, NSView()])
        grid.addRow(with: [makeLabel("刷新间隔（秒）"), refreshField, NSView()])
        grid.addRow(with: [makeLabel("菜单栏显示"), modePopup, NSView()])

        let hint = makeLabel("余额与发放量依赖校准：填入一次当前积分后按消耗自动递减；两次校准之间的差额即期间实际发放。",
                             size: 10, color: .tertiaryLabelColor)
        hint.maximumNumberOfLines = 3
        hint.preferredMaxLayoutWidth = 360

        let saveBtn = NSButton(title: "保存", target: self, action: #selector(save))
        saveBtn.bezelStyle = .rounded
        saveBtn.keyEquivalent = "\r"
        let clearBtn = NSButton(title: "清除校准记录", target: self, action: #selector(clearCalib))
        clearBtn.bezelStyle = .rounded

        let btnRow = hRow([clearBtn, flexibleSpacer(), saveBtn], spacing: 8)

        let stack = NSStackView(views: [grid, hint, notifyCheck, btnRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor, constant: -18)
        ])
        btnRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        win.contentView = container
    }

    private func load() {
        let p = Prefs.shared
        if let b = p.calibrations.last?.1 {
            balanceField.stringValue = fmtNum(b, decimals: 2)
        }
        if let e = p.expireDate {
            let df = DateFormatter()
            df.dateFormat = "yyyy-MM-dd"
            expireField.stringValue = df.string(from: e)
        }
        warnField.stringValue = "\(p.warnDays)"
        lowField.stringValue = fmtNum(p.lowBalance, decimals: 0)
        refreshField.stringValue = "\(Int(p.refreshInterval))"
        notifyCheck.state = p.notifyEnabled ? .on : .off
        switch p.displayMode {
        case "todaySpent": modePopup.selectItem(at: 1)
        case "expireDays": modePopup.selectItem(at: 2)
        default: modePopup.selectItem(at: 0)
        }
    }

    func refreshAccountState() {
        BillingClient.checkLogin { [weak self] ok in
            guard let self = self else { return }
            self.accountLabel.stringValue = ok ? "已登录 · 余额自动刷新" : "未登录"
            self.accountLabel.textColor = ok ? .systemGreen : .secondaryLabelColor
        }
    }

    @objc private func doLogin() { onLogin?() }

    @objc private func doLogout() {
        BillingClient.logout()
        refreshAccountState()
        onChanged?()
    }

    @objc private func fillCurrentBalance() {
        if let b = Prefs.shared.calibrations.last?.1 {
            balanceField.stringValue = fmtNum(b, decimals: 2)
        }
    }

    @objc private func clearCalib() {
        Prefs.shared.clearCalibrations()
        balanceField.stringValue = ""
        onChanged?()
    }

    @objc private func save() {
        let p = Prefs.shared
        if let v = Double(balanceField.stringValue.trimmingCharacters(in: .whitespaces)), v >= 0 {
            let last = p.calibrations.last?.1
            if last == nil || abs((last ?? -1) - v) > 0.001 {
                p.addCalibration(balance: v)
            }
        }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let expText = expireField.stringValue.trimmingCharacters(in: .whitespaces)
        p.expireDate = df.date(from: expText)

        if let w = Int(warnField.stringValue) { p.warnDays = max(0, w) }
        if let l = Double(lowField.stringValue) { p.lowBalance = max(0, l) }
        if let r = Double(refreshField.stringValue) { p.refreshInterval = r }
        p.notifyEnabled = notifyCheck.state == .on
        switch modePopup.indexOfSelectedItem {
        case 1: p.displayMode = "todaySpent"
        case 2: p.displayMode = "expireDays"
        default: p.displayMode = "balance"
        }
        onChanged?()
        window?.close()
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: CardPanel!

    /// 菜单栏图标用 SF Symbols 的模板图：浅色下自动转黑、深色下转白，
    /// 和 App 图标同一套 bolt.fill 比例，不再用彩色 emoji。
    private lazy var boltImage = statusSymbol("bolt.fill")
    private lazy var warnImage = statusSymbol("exclamationmark.triangle.fill")

    private func statusSymbol(_ name: String) -> NSImage {
        let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg) ?? NSImage(size: NSSize(width: 10, height: 14))
        img.isTemplate = true
        return img
    }
    private let popVC = PopoverViewController()
    private var timer: Timer?
    private var settingsWC: SettingsWindowController?
    private var loginWC: LoginWindowController?
    private var lastSnapshot: Snapshot?
    private var clickMonitor: Any?
    private var keyMonitor: Any?
    private var lastToggleAt: Date = .distantPast
    private let queue = DispatchQueue(label: "integra.load", qos: .utility)

    static var currentSnapshot: Snapshot?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusItem()
        panel = CardPanel(content: popVC)
        panel.anchorProvider = { [weak self] in
            guard let b = self?.statusItem.button, let w = b.window else { return nil }
            return w.convertToScreen(b.convert(b.bounds, to: nil))
        }
        requestNotification()
        observeSecondLaunch()

        // 文档截图模式：只用虚构数据渲染一张面板图，不读本机数据、不发网络请求
        if ProcessInfo.processInfo.environment["POINTSBAR_DEMO"] != nil {
            let path = ProcessInfo.processInfo.environment["POINTSBAR_DEMO"] ?? ""
            runDemoScreenshot(to: path.isEmpty ? "/tmp/panel-demo.png" : path)
            return
        }

        popVC.onRefresh = { [weak self] in self?.refresh() }
        popVC.onSettings = { [weak self] in self?.openSettings() }
        popVC.onCalibrate = { [weak self] in self?.calibrate() }
        popVC.onLogin = { [weak self] in self?.openLogin() }
        popVC.onCheckin = { [weak self] in self?.claimCheckin() }
        popVC.onAutoRefreshChange = { [weak self] on in
            self?.startTimer()
            if on { self?.refresh() }
        }

        WebWarmup.shared.warm { [weak self] in
            CookieVault.restore { ok in
                dbgLog("cookie restore=\(ok)")
                self?.refresh(alsoSaveCookie: true)
            }
        }
        startTimer()

        if ProcessInfo.processInfo.environment["POINTSBAR_LOGIN"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                self?.openLogin()
            }
        }

        // 调试用：启动即展开面板，便于截图核对
        if ProcessInfo.processInfo.environment["POINTSBAR_SHOW"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                self?.togglePopover()
            }
        }

        NotificationCenter.default.addObserver(self, selector: #selector(appBecameActive),
                                               name: NSApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appResignedActive),
                                               name: NSApplication.didResignActiveNotification, object: nil)
    }

    /// 再次双击图标时，第二个进程会在 main.swift 里抢锁失败并退出，
    /// 退出前发一条通知过来。这里把已有面板亮出来，行为上就像只开了一次。
    private func observeSecondLaunch() {
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("cn.local.integra.bar.activate"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, !self.panel.isShown else { return }
            self.refresh()
            guard let b = self.statusItem.button, let bw = b.window else { return }
            NSApp.activate(ignoringOtherApps: true)
            self.panel.show(anchor: bw.convertToScreen(b.convert(b.bounds, to: nil)))
            self.startDismissMonitor()
        }
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.title = "--"
            b.image = boltImage
            b.imagePosition = .imageLeading
            b.imageHugsTitle = true
            b.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            b.target = self
            b.action = #selector(statusItemClicked)
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    /// 面板内部点击正常响应，点到面板外（含其他窗口、桌面）立即收起
    private func startDismissMonitor() {
        stopDismissMonitor()
        panel.onClose = { [weak self] in self?.stopDismissMonitor() }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self = self, self.panel.isShown else { return event }
            if event.keyCode == 53 {                       // esc
                self.panel.close()
                return nil
            }
            return event
        }
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self = self, self.panel.isShown else { return event }
            let point = NSEvent.mouseLocation
            if self.panel.window.frame.contains(point) {
                return event
            }
            if let btn = self.statusItem.button, let win = btn.window {
                let rect = win.convertToScreen(btn.convert(btn.bounds, to: nil))
                if rect.contains(point) { return event }
            }
            self.panel.close()
            return event
        }
    }

    private func stopDismissMonitor() {
        if let m = clickMonitor {
            NSEvent.removeMonitor(m)
            clickMonitor = nil
        }
        if let m = keyMonitor {
            NSEvent.removeMonitor(m)
            keyMonitor = nil
        }
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: Prefs.shared.refreshInterval, repeats: true) { [weak self] _ in
            guard Prefs.shared.autoRefresh else { return }
            self?.refresh()
        }
    }

    @objc private func appBecameActive() { refresh() }

    @objc private func appResignedActive() {
        guard Date().timeIntervalSince(lastToggleAt) > 0.3 else { return }
        if panel.isShown { panel.close() }
    }

    @objc private func statusItemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func showContextMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "立即刷新", action: #selector(menuRefresh), keyEquivalent: "r").target = self
        menu.addItem(withTitle: "校准余额…", action: #selector(menuCalibrate), keyEquivalent: "").target = self
        menu.addItem(withTitle: "设置…", action: #selector(menuSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出", action: #selector(menuQuit), keyEquivalent: "q").target = self
        if let b = statusItem.button {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.height + 4), in: b)
        }
    }

    @objc private func menuRefresh() { refresh() }
    @objc private func menuCalibrate() { calibrate() }
    @objc private func menuSettings() { openSettings() }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    private func togglePopover() {
        lastToggleAt = Date()
        if panel.isShown {
            panel.close()
            return
        }
        refresh()
        if let b = statusItem.button, let bw = b.window {
            NSApp.activate(ignoringOtherApps: true)
            panel.show(anchor: bw.convertToScreen(b.convert(b.bounds, to: nil)))
            startDismissMonitor()
        }
        if ProcessInfo.processInfo.environment["POINTSBAR_MB"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard let b = self?.statusItem.button, let rep = b.bitmapImageRepForCachingDisplay(in: b.bounds) else { return }
                b.cacheDisplay(in: b.bounds, to: rep)
                if let d = rep.representation(using: .png, properties: [:]) {
                    try? d.write(to: URL(fileURLWithPath: "/tmp/menubar.png"))
                }
            }
        }
        if ProcessInfo.processInfo.environment["POINTSBAR_DUMP"] != nil {
            for t in [0.3, 0.8, 1.5, 3.0] {
                DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in
                    self?.dumpFrames(tag: "t=\(t)")
                }
            }
        }
    }

    /// 文档截图：用 DemoData 的虚构数据渲染面板，落盘成 PNG 后退出。
    /// 只在 `POINTSBAR_DEMO` 下调用，正常运行时不会执行。
    private func runDemoScreenshot(to path: String) {
        let snap = DemoData.snapshot()
        AppDelegate.currentSnapshot = snap
        popVC.render(snap)
        applyTitle(snap)
        guard let b = statusItem.button, let bw = b.window else { return }
        panel.show(anchor: bw.convertToScreen(b.convert(b.bounds, to: nil)))
        if ProcessInfo.processInfo.environment["POINTSBAR_HOVER"] != nil {
            forceHoverPreview(in: popVC.view)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            // 不抢焦点，否则搜索框会带着光标入镜
            self?.panel.window.makeFirstResponder(nil)
            self?.writePanelImage(to: path)
            NSApp.terminate(nil)
        }
    }

    /// 截图核对用：把指定按钮/分段控件的悬停态打开，肉眼确认反馈效果
    private func forceHoverPreview(in view: NSView) {
        for sub in view.subviews {
            if let b = sub as? HoverButton { b.previewHover(true) }
            if let seg = sub as? SegmentedControl, seg.items == ["7 天", "30 天", "全部"] {
                seg.previewHover(2)
            }
            forceHoverPreview(in: sub)
        }
    }

    /// 把面板根图层渲染成 2x PNG（透明角、圆角、阴影形状都保留）
    private func writePanelImage(to path: String) {
        let win = panel.window
        guard let layer = win.contentView?.layer else { return }
        let scale: CGFloat = 2
        let w = Int(layer.bounds.width * scale), h = Int(layer.bounds.height * scale)
        guard w > 0, h > 0,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) else { return }
        ctx.scaleBy(x: scale, y: scale)
        // 图层渲染出来是 y 轴朝下的，翻一次才是正的
        ctx.translateBy(x: 0, y: layer.bounds.height)
        ctx.scaleBy(x: 1, y: -1)
        layer.render(in: ctx)
        guard let img = ctx.makeImage() else { return }
        let rep = NSBitmapImageRep(cgImage: img)
        rep.size = NSSize(width: layer.bounds.width, height: layer.bounds.height)
        guard let data = rep.representation(using: .png, properties: [:]) else { return }
        try? data.write(to: URL(fileURLWithPath: path))
        dbgLog("demo screenshot -> \(path) (\(w)x\(h))")
    }

    private func dumpFrames(tag: String = "") {
        guard let win = panel?.window else { return }
        var out = ""
        out += "== popover \(tag) ==\n"
        out += "screen=\(NSScreen.main?.frame ?? .zero) visible=\(NSScreen.main?.visibleFrame ?? .zero)\n"

        out += "window.frame=\(win.frame)\n"
        out += "window.contentLayoutRect=\(win.contentLayoutRect)\n"
        out += "window.contentView.frame=\(win.contentView?.frame ?? .zero)\n"
        out += "vc.view.frame=\(popVC.view.frame) bounds=\(popVC.view.bounds)\n"
        if let b = statusItem.button, let bw = b.window {
            out += "anchor: btn.frame=\(b.frame) btn.window.frame=\(bw.frame)\n"
            out += "anchor: btn.boundsInScreen=\(bw.convertToScreen(b.convert(b.bounds, to: nil)))\n"
        }
        out += "window.class=\(type(of: win)) mask=\(win.styleMask.rawValue) bg=\(String(describing: win.backgroundColor)) alpha=\(win.alphaValue)\n"
        var cur: NSView? = win.contentView
        while let v = cur {
            out += "chain: \(type(of: v)) frame=\(v.frame) bounds=\(v.bounds) clip=\(v.layer?.masksToBounds ?? false) sub=\(v.subviews.count)\n"
            if v !== win.contentView {
                out += "  siblings: " + v.subviews.map { "\(type(of: $0)):\($0.frame)" }.joined(separator: " | ") + "\n"
            }
            cur = v.superview
        }
        func walk(_ v: NSView, _ d: Int) {
            let pad = String(repeating: "  ", count: d)
            out += "\(pad)\(type(of: v)) frame=\(v.frame) bounds=\(v.bounds)\n"
            for s in v.subviews { walk(s, d + 1) }
        }
        if let cv = win.contentView { walk(cv, 0) }
        if ProcessInfo.processInfo.environment["POINTSBAR_SNAP"] != nil, let layer = win.contentView?.layer {
            let scale: CGFloat = 2
            let w = Int(layer.bounds.width * scale), h = Int(layer.bounds.height * scale)
            if let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue) {
                ctx.scaleBy(x: scale, y: scale)
                layer.render(in: ctx)
                if let img = ctx.makeImage() {
                    let rep = NSBitmapImageRep(cgImage: img)
                    if let d = rep.representation(using: .png, properties: [:]) {
                        try? d.write(to: URL(fileURLWithPath: "/tmp/integra-card.png"))
                    }
                }
            }
        }
        let h = FileHandle(forWritingAtPath: "/tmp/integra-frames.txt")
        if let h = h { h.seekToEndOfFile(); h.write(out.data(using: .utf8)!); h.closeFile() } else { try? out.write(toFile: "/tmp/integra-frames.txt", atomically: true, encoding: .utf8) }
    }

    func refresh(alsoSaveCookie: Bool = false) {
        queue.async { [weak self] in
            let base = DataStore.shared.load()
            DispatchQueue.main.async {
                guard let self = self else { return }
                // 余额和签到并行发，两个都 200~400ms，串行会让面板晚半秒才填满
                var remote: BillingSnapshot?
                var checkin: CheckinSnapshot?
                var expiry: ExpiryInfo?
                let group = DispatchGroup()
                group.enter()
                BillingClient.shared.fetch { r in
                    remote = r
                    // 到期明细依赖上一步返回的 PackageCodes，只能接在后面，
                    // 但这条链和签到那条是并行的，总耗时仍是两跳
                    guard let codes = r?.packageCodes, !codes.isEmpty else {
                        group.leave()
                        return
                    }
                    group.enter()
                    ExpiryClient.shared.fetch(codes: codes) { e in
                        expiry = e
                        group.leave()
                    }
                    group.leave()
                }
                group.enter()
                CheckinClient.shared.fetch { c in checkin = c; group.leave() }
                group.notify(queue: .main) {
                    var snap = base
                    if let r = remote {
                        snap.balance = r.remain
                        snap.balanceIsLive = true
                        snap.totalQuota = r.total
                        snap.isPaidUser = r.isPaid
                        snap.remoteError = nil
                        if let e = r.endDate { snap.expireDate = e }
                        if alsoSaveCookie { CookieVault.saveCurrent() }
                    } else {
                        snap.balanceIsLive = false
                        snap.remoteError = BillingClient.shared.lastError
                    }
                    if let e = expiry {
                        snap.expiringCredits = e.nextCredits
                        snap.expiringDate = e.nextDate
                        snap.expiringReason = e.nextReason
                        snap.liveBatches = e.liveBatches
                        // 批次里的最早到期日就是这个账号真实的到期日，
                        // 覆盖设置里手填的值（手动填写是接口没有这数据时的退路）
                        snap.expireDate = e.nextDate
                    }
                    snap.checkin = checkin
                    self.lastSnapshot = snap
                    AppDelegate.currentSnapshot = snap
                    self.applyTitle(snap)
                    self.popVC.render(snap)
                    self.panel?.syncLayout()
                    self.checkNotifications(snap)
                }
            }
        }
    }

    private func applyTitle(_ s: Snapshot) {
        guard let b = statusItem.button else { return }
        var text: String
        switch Prefs.shared.displayMode {
        case "todaySpent":
            text = "-" + fmtNum(s.todaySpent, decimals: 1)
        case "expireDays":
            text = s.daysLeft.map { "\($0)天" } ?? "--"
        default:
            if let bal = s.balance {
                text = fmtNum(bal, decimals: 0)
            } else {
                text = "-" + fmtNum(s.todaySpent, decimals: 1)
            }
        }
        var warn = false
        if let dl = s.daysLeft, dl <= Prefs.shared.warnDays { warn = true }
        if let bal = s.balance, bal <= Prefs.shared.lowBalance { warn = true }
        b.image = warn ? warnImage : boltImage
        b.title = text
        if let logPath = ProcessInfo.processInfo.environment["POINTSBAR_LOG"] {
            let msg = "menubar=\(b.title) | balance=\(s.balance.map { String(format: "%.2f", $0) } ?? "nil") | total=\(s.totalQuota.map { String(format: "%.2f", $0) } ?? "nil") | live=\(s.balanceIsLive) | today=\(String(format: "%.2f", s.todaySpent)) | requests=\(s.records.count)\n"
            if let h = FileHandle(forWritingAtPath: logPath) {
                h.seekToEndOfFile(); h.write(msg.data(using: .utf8)!); h.closeFile()
            } else {
                try? msg.write(toFile: logPath, atomically: true, encoding: .utf8)
            }
        }
    }

    private func calibrate() {
        let alert = NSAlert()
        alert.messageText = "校准当前积分余额"
        alert.informativeText = "填入你在 WorkBuddy 里看到的可用积分。之后会按消耗自动递减，并据此推算每日发放量。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.placeholderString = "例如 1200"
        if let b = Prefs.shared.calibrations.last?.1 {
            field.stringValue = fmtNum(b, decimals: 2)
        }
        alert.accessoryView = field
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn,
           let v = Double(field.stringValue.trimmingCharacters(in: .whitespaces)), v >= 0 {
            Prefs.shared.addCalibration(balance: v)
            refresh()
        }
    }

    /// 点签到卡：直接调签到接口（body 就是 `{}`，和客户端里 claimDailyCheckin 一致）。
    /// 比跳网页少一步，也不用担心跳过去登录态丢了。失败了把服务端原话弹出来。
    private func claimCheckin() {
        guard lastSnapshot?.checkin?.todayCheckedIn == false else { return }
        popVC.setCheckingIn(true)
        CheckinClient.shared.claim { [weak self] claim, err in
            guard let self = self else { return }
            self.popVC.setCheckingIn(false)
            if let c = claim {
                self.popVC.showClaimed(credits: c.credit)
                self.refresh()
            } else {
                NSApp.activate(ignoringOtherApps: true)
                let alert = NSAlert()
                alert.messageText = "签到没成功"
                alert.informativeText = err ?? "未知错误"
                alert.addButton(withTitle: "好")
                alert.runModal()
            }
        }
    }

    private func openLogin() {
        if panel.isShown { panel.close() }
        if loginWC == nil {
            let wc = LoginWindowController()
            wc.onLoggedIn = { [weak self] in
                guard let self = self else { return }
                self.refresh()
                self.settingsWC?.refreshAccountState()
                // 等窗口关闭流程走完再释放控制器
                DispatchQueue.main.async {
                    self.loginWC = nil
                }
            }
            loginWC = wc
        }
        loginWC?.showWindow(nil)
        loginWC?.window?.makeKeyAndOrderFront(nil)
    }

    private func openSettings() {
        if settingsWC == nil {
            settingsWC = SettingsWindowController()
            settingsWC?.onChanged = { [weak self] in
                self?.startTimer()
                self?.refresh()
            }
            settingsWC?.onLogin = { [weak self] in self?.openLogin() }
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWC?.window?.makeKeyAndOrderFront(nil)
    }

    // MARK: 通知

    private func requestNotification() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func checkNotifications(_ s: Snapshot) {
        guard Prefs.shared.notifyEnabled else { return }
        let today = dayKey(Date())

        if let dl = s.daysLeft, dl <= Prefs.shared.warnDays, Prefs.shared.lastExpireNotice != today {
            let bal = s.balance.map { fmtNum($0, decimals: 1) } ?? "-"
            notify(title: "积分即将过期", body: "还剩 \(dl) 天到期，当前余额 \(bal)。")
            Prefs.shared.lastExpireNotice = today
        }

        if let bal = s.balance, bal <= Prefs.shared.lowBalance, Prefs.shared.lastLowNotice != today {
            notify(title: "积分余额偏低",
                   body: "当前余额 \(fmtNum(bal, decimals: 1))，低于阈值 \(fmtNum(Prefs.shared.lowBalance, decimals: 0))。")
            Prefs.shared.lastLowNotice = today
        }
    }

    private func notify(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString,
                                        content: content,
                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false))
        UNUserNotificationCenter.current().add(req, withCompletionHandler: nil)
    }
}


