import Cocoa

/// The clipboard history list that pops up at the pointer.
final class PickerView: NSView {
    static let width: CGFloat = 400
    static let rowH: CGFloat = 48
    static let header: CGFloat = 46
    static let footer: CGFloat = 28
    static let maxRows = 8

    var items: [ClipboardStore.Item] = []
    var filter = ""
    var selected = 0
    var offset: CGFloat = 0
    var imageURL: (ClipboardStore.Item) -> URL? = { _ in nil }
    /// Only for preview images: paints a stand-in for the frosted glass.
    var paintBackdrop = false
    private var thumbs: [String: NSImage] = [:]

    override var isFlipped: Bool { true }

    static func height(rows: Int) -> CGFloat { header + CGFloat(min(max(rows, 2), maxRows)) * rowH + footer }
    var listRect: NSRect { NSRect(x: 0, y: Self.header, width: bounds.width, height: bounds.height - Self.header - Self.footer) }

    func row(at p: NSPoint) -> Int? {
        guard listRect.contains(p) else { return nil }
        let i = Int((p.y - Self.header + offset) / Self.rowH)
        return items.indices.contains(i) ? i : nil
    }

    func ensureVisible() {
        let top = CGFloat(selected) * Self.rowH
        if top < offset { offset = top }
        else if top + Self.rowH > offset + listRect.height { offset = top + Self.rowH - listRect.height }
        needsDisplay = true
    }

    override func scrollWheel(with e: NSEvent) {
        let maxOff = max(0, CGFloat(items.count) * Self.rowH - listRect.height)
        offset = min(max(0, offset - e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 1 : 12)), maxOff)
        needsDisplay = true
    }

    private func thumb(_ it: ClipboardStore.Item) -> NSImage? {
        guard let name = it.image else { return nil }
        if let t = thumbs[name] { return t }
        guard let url = imageURL(it), let img = NSImage(contentsOf: url) else { return nil }
        thumbs[name] = img
        return img
    }

    private static func ago(_ d: Date) -> String {
        let s = Date().timeIntervalSince(d)
        if s < 60 { return "just now" }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f.localizedString(for: d, relativeTo: Date())
    }

    private func texts(_ it: ClipboardStore.Item) -> (String, String) {
        switch it.kind {
        case "image":
            return ("Image", "\(it.width ?? 0)×\(it.height ?? 0) · \(Self.ago(it.date))")
        case "files":
            let names = (it.files ?? []).map { ($0 as NSString).lastPathComponent }
            return (names.joined(separator: ", "), "\(names.count) file\(names.count == 1 ? "" : "s") · \(Self.ago(it.date))")
        default:
            let t = it.text ?? ""
            let one = t.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }.joined(separator: "  ⏎  ")
            return (String(one.prefix(300)), "\(t.count) character\(t.count == 1 ? "" : "s") · \(Self.ago(it.date))")
        }
    }

    override func draw(_ dirty: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let ink = NSColor(white: dark ? 1 : 0.1, alpha: 1)
        let gray = NSColor(white: dark ? 1 : 0, alpha: dark ? 0.5 : 0.45)
        let faint = NSColor(white: dark ? 1 : 0, alpha: dark ? 0.08 : 0.06)
        let bg = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 14, yRadius: 14)
        if paintBackdrop {
            (dark ? NSColor(white: 0.16, alpha: 0.94) : NSColor(white: 0.97, alpha: 0.94)).setFill()
            bg.fill()
        }
        NSColor(white: dark ? 1 : 0, alpha: dark ? 0.14 : 0.10).setStroke()
        bg.stroke()

        // Header: search text and count.
        if let g = symbol("magnifyingglass", size: 13, color: gray) { drawImage(g, centeredAt: NSPoint(x: 24, y: Self.header / 2)) }
        let headRect = NSRect(x: 40, y: 0, width: bounds.width - 110, height: Self.header)
        if filter.isEmpty {
            drawText("Type to search", in: headRect, font: .systemFont(ofSize: 14), color: gray)
        } else {
            drawText(filter + "▏", in: headRect, font: .systemFont(ofSize: 14, weight: .medium), color: ink)
        }
        drawText("\(items.count)", in: NSRect(x: bounds.width - 70, y: 0, width: 54, height: Self.header),
                 font: .systemFont(ofSize: 12), color: gray, align: .right)
        faint.setFill()
        NSRect(x: 0, y: Self.header - 1, width: bounds.width, height: 1).fill()

        // Rows.
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: listRect).addClip()
        if items.isEmpty {
            drawText(filter.isEmpty ? "Nothing copied yet" : "No matches", in: listRect,
                     font: .systemFont(ofSize: 13), color: gray, align: .center)
        }
        for (i, it) in items.enumerated() {
            let y = Self.header + CGFloat(i) * Self.rowH - offset
            if y + Self.rowH < Self.header || y > listRect.maxY { continue }
            if i == selected {
                NSColor.controlAccentColor.withAlphaComponent(0.9).setFill()
                NSBezierPath(roundedRect: NSRect(x: 8, y: y + 3, width: bounds.width - 16, height: Self.rowH - 6),
                             xRadius: 8, yRadius: 8).fill()
            }
            let box = NSRect(x: 16, y: y + 7, width: 34, height: 34)
            (i == selected ? NSColor(white: 1, alpha: 0.18) : faint).setFill()
            NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).fill()
            switch it.kind {
            case "image":
                if let img = thumb(it), img.size.width > 0, img.size.height > 0 {
                    let s = min(box.width / img.size.width, box.height / img.size.height)
                    let w = img.size.width * s, h = img.size.height * s
                    img.draw(in: NSRect(x: box.midX - w / 2, y: box.midY - h / 2, width: w, height: h),
                             from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                }
            case "files":
                if let first = it.files?.first {
                    NSWorkspace.shared.icon(forFile: first).draw(in: box.insetBy(dx: 2, dy: 2), from: .zero,
                        operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                }
            default:
                if let g = symbol("text.alignleft", size: 13, color: i == selected ? .white : gray) {
                    drawImage(g, centeredAt: NSPoint(x: box.midX, y: box.midY))
                }
            }
            let (title, sub) = texts(it)
            let x: CGFloat = 60, w = bounds.width - x - 16
            drawText(title, in: NSRect(x: x, y: y + 7, width: w, height: 18),
                     font: .systemFont(ofSize: 13, weight: .medium), color: i == selected ? .white : ink, vCenter: false)
            drawText(sub, in: NSRect(x: x, y: y + 26, width: w, height: 16), font: .systemFont(ofSize: 11),
                     color: i == selected ? NSColor(white: 1, alpha: 0.8) : gray, vCenter: false)
        }
        NSGraphicsContext.restoreGraphicsState()

        drawText("↑↓ choose   ⏎ paste   ⌘⌫ remove   esc close",
                 in: NSRect(x: 0, y: bounds.height - Self.footer - 2, width: bounds.width, height: Self.footer),
                 font: .systemFont(ofSize: 10.5), color: gray.withAlphaComponent(0.6), align: .center)
    }
}

final class ClipboardPicker {
    let store: ClipboardStore
    let view = PickerView(frame: NSRect(x: 0, y: 0, width: PickerView.width, height: PickerView.height(rows: 8)))
    lazy var panel: OverlayPanel = {
        let p = OverlayPanel(size: view.frame.size)
        let root = NSView(frame: view.frame)
        let mask = NSImage(size: NSSize(width: 29, height: 29), flipped: false) { r in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14)
        mask.resizingMode = .stretch
        let glass = frostedGlass(frame: root.bounds, mask: mask)
        glass.autoresizingMask = [.width, .height]
        view.autoresizingMask = [.width, .height]
        root.addSubview(glass)
        root.addSubview(view)
        p.contentView = root
        p.hasShadow = true
        p.ignoresMouseEvents = false        // lets the scroll wheel scroll the list
        return p
    }()
    var pasteOnSelect = true
    private var timer: Timer?
    private var lastMouse = NSPoint(x: -1, y: -1)

    var isVisible: Bool { panel.isVisible }

    init(store: ClipboardStore) {
        self.store = store
        view.imageURL = { [weak store] in store?.imageURL($0) }
        store.onChange = { [weak self] in if self?.isVisible == true { self?.refresh() } }
    }

    func show() {
        view.filter = ""
        view.selected = 0
        view.offset = 0
        refresh()
        let m = NSEvent.mouseLocation
        let h = PickerView.height(rows: store.items.count), w = PickerView.width
        let vf = screenFor(m).visibleFrame
        let x = min(max(m.x - 24, vf.minX + 8), vf.maxX - w - 8)
        let y = min(max(m.y - h + 24, vf.minY + 8), vf.maxY - h - 8)
        panel.setFrame(NSRect(x: x, y: y, width: w, height: h), display: true)
        panel.invalidateShadow()
        lastMouse = m
        panel.fadeIn()
        timer?.invalidate()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func refresh() {
        let f = view.filter.lowercased()
        view.items = f.isEmpty ? store.items : store.items.filter { it in
            switch it.kind {
            case "image": return "image".contains(f)
            case "files": return (it.files ?? []).contains { ($0 as NSString).lastPathComponent.lowercased().contains(f) }
            default: return (it.text ?? "").lowercased().contains(f)
            }
        }
        view.selected = min(view.selected, max(0, view.items.count - 1))
        view.ensureVisible()
    }

    private func localPoint(_ m: NSPoint) -> NSPoint { view.convert(panel.convertPoint(fromScreen: m), from: nil) }

    func tick() {
        let m = NSEvent.mouseLocation
        guard m != lastMouse else { return }
        lastMouse = m
        if let r = view.row(at: localPoint(m)), r != view.selected { view.selected = r; view.needsDisplay = true }
    }

    func pick(_ i: Int) {
        guard view.items.indices.contains(i) else { return }
        let it = view.items[i]
        close()
        store.restore(it)
        if pasteOnSelect, let v = Keys.parse("cmd+v") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { Keys.post(v) }
        }
    }

    func close() {
        timer?.invalidate()
        timer = nil
        panel.orderOut(nil)
    }

    private func typed(_ e: CGEvent) -> String {
        var len = 0
        var buf = [UniChar](repeating: 0, count: 8)
        e.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &len, unicodeString: &buf)
        return String(utf16CodeUnits: buf, count: len)
    }

    /// Mouse and key events while the list is open. Returns true to swallow the event.
    func handle(_ type: CGEventType, _ e: CGEvent) -> Bool {
        let m = NSEvent.mouseLocation
        switch type {
        case .leftMouseDown:
            if panel.frame.contains(m) {
                if let r = view.row(at: localPoint(m)) { pick(r) }
                return true
            }
            close()
            return false
        case .rightMouseDown:
            if panel.frame.contains(m) { return true }
            close()
            return false
        case .otherMouseDown:
            close()
            return true
        case .keyDown:
            let code = e.getIntegerValueField(.keyboardEventKeycode)
            switch code {
            case 53: close()
            case 36, 76: pick(view.selected)
            case 126: if view.selected > 0 { view.selected -= 1; view.ensureVisible() }
            case 125: if view.selected < view.items.count - 1 { view.selected += 1; view.ensureVisible() }
            case 51:
                if e.flags.contains(.maskCommand) {
                    if view.items.indices.contains(view.selected) { store.remove(view.items[view.selected]); refresh() }
                } else if !view.filter.isEmpty {
                    view.filter.removeLast()
                    refresh()
                }
            default:
                if e.flags.intersection([.maskCommand, .maskControl]).isEmpty {
                    let s = typed(e)
                    if !s.isEmpty, s.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) {
                        view.filter += s
                        view.selected = 0
                        view.offset = 0
                        refresh()
                    }
                }
            }
            return true
        default:
            return false
        }
    }
}
