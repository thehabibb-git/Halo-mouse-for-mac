import Cocoa

let logiCoral = NSColor(srgbRed: 0.91, green: 0.29, blue: 0.29, alpha: 1)

/// Finds an app from a name ("Notes") or a path ("/Applications/Notes.app").
func appURL(_ value: String?) -> URL? {
    guard let v = value, !v.isEmpty else { return nil }
    let fm = FileManager.default
    if v.hasPrefix("/") || v.hasPrefix("~") {
        let p = (v as NSString).expandingTildeInPath
        return p.hasSuffix(".app") && fm.fileExists(atPath: p) ? URL(fileURLWithPath: p) : nil
    }
    let home = fm.homeDirectoryForCurrentUser.path
    for dir in ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                "/Applications/Utilities", "\(home)/Applications", "/System/Library/CoreServices"] {
        let p = "\(dir)/\(v).app"
        if fm.fileExists(atPath: p) { return URL(fileURLWithPath: p) }
    }
    return nil
}

/// The picture for a ring item: its SF Symbol, or the app's own icon for an app with no symbol set.
func ringIcon(_ item: RingItem, size: CGFloat, color: NSColor) -> NSImage? {
    if let name = item.icon, !name.isEmpty { return symbol(name, size: size, color: color) }
    if item.action.type == "open", let url = appURL(item.action.value) {
        let img = NSWorkspace.shared.icon(forFile: url.path)
        img.size = NSSize(width: size * 1.9, height: size * 1.9)
        return img
    }
    return symbol("questionmark", size: size, color: color)
}

/// The ring in the Logi Options+ style: eight round bubbles floating around a small cancel button,
/// each with a name card on the outside. The bubble under the pointer turns coral.
class RingView: NSView {
    static let side: CGFloat = 600
    let ringR: CGFloat = 90
    let bubbleR: CGFloat = 24
    let cancelR: CGFloat = 15
    var outerR: CGFloat { ringR + bubbleR }
    var deadZone: CGFloat { 24 }
    var items: [RingItem] = []
    var hovered: Int?
    var centerHot = false
    var showLabels = true

    override var isFlipped: Bool { false }
    var mid: NSPoint { NSPoint(x: bounds.midX, y: bounds.midY) }

    /// Angle (degrees, counter-clockwise from +x) of slot i; slot 0 is at the top, then clockwise.
    static func centerAngle(_ i: Int, _ n: Int) -> CGFloat { 90 - CGFloat(i) * 360 / CGFloat(n) }

    static func index(forAngle radians: CGFloat, count n: Int) -> Int? {
        guard n > 0 else { return nil }
        var best = 0, bestD = CGFloat.greatestFiniteMagnitude
        for i in 0..<n {
            let a = centerAngle(i, n) * .pi / 180
            let d = abs(atan2(sin(radians - a), cos(radians - a)))
            if d < bestD { bestD = d; best = i }
        }
        return best
    }

    func bubbleCenter(_ i: Int) -> NSPoint {
        let a = Self.centerAngle(i, items.count) * .pi / 180
        return NSPoint(x: mid.x + ringR * cos(a), y: mid.y + ringR * sin(a))
    }

    /// Which bubble a point is on (for clicking in the settings window).
    func bubble(at p: NSPoint) -> Int? {
        items.indices.first { hypot(p.x - bubbleCenter($0).x, p.y - bubbleCenter($0).y) <= bubbleR + 6 }
    }

    private func withShadow(_ draw: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        let s = NSShadow()
        s.shadowColor = NSColor.black.withAlphaComponent(0.22)
        s.shadowBlurRadius = 10
        s.shadowOffset = NSSize(width: 0, height: -2)
        s.set()
        draw()
        NSGraphicsContext.restoreGraphicsState()
    }

    override func draw(_ dirty: NSRect) {
        let n = items.count
        guard n > 0 else { return }
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let ink = NSColor(white: 0.07, alpha: 1)

        // Cancel button in the middle.
        let cancel = NSRect(x: mid.x - cancelR, y: mid.y - cancelR, width: cancelR * 2, height: cancelR * 2)
        (centerHot ? logiCoral : NSColor(white: dark ? 0.25 : 0.93, alpha: 1)).setFill()
        NSBezierPath(ovalIn: cancel).fill()
        if let x = symbol("xmark", size: 9, color: centerHot ? .white : NSColor(white: dark ? 0.85 : 0.2, alpha: 1),
                          weight: .bold) {
            drawImage(x, centeredAt: mid)
        }

        let font = NSFont.systemFont(ofSize: 13, weight: .medium)
        for i in 0..<n {
            let item = items[i]
            let p = bubbleCenter(i)
            let hot = i == hovered
            let r = hot ? bubbleR + 2 : bubbleR
            let circle = NSBezierPath(ovalIn: NSRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            withShadow { (hot ? logiCoral : ink).setFill(); circle.fill() }
            if let img = ringIcon(item, size: 17, color: .white) { drawImage(img, centeredAt: p) }

            guard showLabels else { continue }
            // Name card outside the bubble.
            let text = NSAttributedString(string: item.name, attributes: [
                .font: font, .foregroundColor: dark ? NSColor.white : ink])
            let ts = text.size()
            let w = ceil(ts.width) + 28, h: CGFloat = 34
            let a = Self.centerAngle(i, n) * .pi / 180
            let dx = cos(a), dy = sin(a)
            let reach = min(abs(dx) > 0.001 ? (w / 2) / abs(dx) : .greatestFiniteMagnitude,
                            abs(dy) > 0.001 ? (h / 2) / abs(dy) : .greatestFiniteMagnitude)
            let d = bubbleR + 12 + reach
            let c = NSPoint(x: p.x + dx * d, y: p.y + dy * d)
            let card = NSRect(x: (c.x - w / 2).rounded(), y: (c.y - h / 2).rounded(), width: w, height: h)
            withShadow {
                (dark ? ink : NSColor.white).setFill()
                NSBezierPath(roundedRect: card, xRadius: 3, yRadius: 3).fill()
            }
            NSColor(white: dark ? 1 : 0, alpha: 0.07).setStroke()
            NSBezierPath(roundedRect: card.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3).stroke()
            text.draw(at: NSPoint(x: card.midX - ts.width / 2, y: card.midY - ts.height / 2))
        }
    }
}

/// A frosted-glass background in any shape, following light and dark mode.
func frostedGlass(frame: NSRect, mask: NSImage) -> NSVisualEffectView {
    let v = NSVisualEffectView(frame: frame)
    v.material = .popover
    v.blendingMode = .behindWindow
    v.state = .active
    v.maskImage = mask
    return v
}

/// Shows the ring at the pointer. Hold the trigger button, move toward an action and let go;
/// or click the trigger quickly and then click an action. Letting go or clicking on the × cancels.
final class ActionsRing {
    let view = RingView(frame: NSRect(x: 0, y: 0, width: RingView.side, height: RingView.side))
    lazy var panel: OverlayPanel = {
        let p = OverlayPanel(size: view.frame.size)
        p.contentView = view
        p.ignoresMouseEvents = true
        return p
    }()
    var onAction: ((Action) -> Void)?
    private(set) var triggerButton: Int?
    private var triggerHeld = false
    private var shownAt = Date()
    private var timer: Timer?

    var isVisible: Bool { panel.isVisible }
    var center: NSPoint { NSPoint(x: panel.frame.midX, y: panel.frame.midY) }

    func show(_ items: [RingItem], labels: Bool, trigger: Int?, held: Bool) {
        guard !items.isEmpty else { return }
        view.items = items
        view.showLabels = labels
        view.hovered = nil
        view.centerHot = false
        triggerButton = trigger
        triggerHeld = held
        shownAt = Date()
        // Keep the bubbles on screen; the name cards may run off the edge.
        let keep = view.outerR + 12, half = RingView.side / 2
        let m = NSEvent.mouseLocation
        let f = screenFor(m).frame
        let c = NSPoint(x: min(max(m.x, f.minX + keep), f.maxX - keep),
                        y: min(max(m.y, f.minY + keep), f.maxY - keep))
        panel.setFrame(NSRect(x: c.x - half, y: c.y - half, width: half * 2, height: half * 2), display: true)
        view.needsDisplay = true
        panel.fadeIn()
        timer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 90, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func pointer() -> (dist: CGFloat, angle: CGFloat) {
        let m = NSEvent.mouseLocation
        let dx = m.x - center.x, dy = m.y - center.y
        return (hypot(dx, dy), atan2(dy, dx))
    }

    func tick() {
        guard isVisible else { return }
        let p = pointer()
        let inCenter = p.dist <= view.deadZone
        let h = inCenter ? nil : RingView.index(forAngle: p.angle, count: view.items.count)
        if h != view.hovered || inCenter != view.centerHot {
            view.hovered = h
            view.centerHot = inCenter
            view.needsDisplay = true
        }
    }

    func triggerReleased() {
        triggerHeld = false
        tick()
        // A quick tap leaves the ring open for clicking; letting go on the × closes it.
        guard isVisible, Date().timeIntervalSince(shownAt) > 0.2 else { return }
        if let i = view.hovered { select(i) } else { close() }
    }

    func select(_ i: Int) {
        let action = view.items[i].action
        close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { self.onAction?(action) }
    }

    func close() {
        timer?.invalidate()
        timer = nil
        triggerHeld = false
        panel.orderOut(nil)
    }

    /// Mouse and key events while the ring is open. Returns true to swallow the event.
    func handle(_ type: CGEventType, _ e: CGEvent) -> Bool {
        switch type {
        case .leftMouseDown:
            tick()
            let p = pointer()
            if let i = view.hovered, p.dist <= view.outerR + 60 { select(i) } else { close() }
            return true
        case .rightMouseDown, .otherMouseDown:
            close()
            return true
        case .keyDown:
            if e.getIntegerValueField(.keyboardEventKeycode) == 53 { close() }   // esc
            return true
        default:
            return false
        }
    }
}
