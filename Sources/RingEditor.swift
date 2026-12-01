import Cocoa
import UniformTypeIdentifiers

/// A menu item that runs a closure.
final class BlockMenuItem: NSMenuItem {
    private var block: () -> Void = {}
    convenience init(_ title: String, image: NSImage? = nil, on: Bool = false, _ block: @escaping () -> Void) {
        self.init(title: title, action: #selector(fire), keyEquivalent: "")
        self.block = block
        self.target = self
        self.image = image
        self.state = on ? .on : .off
    }
    @objc private func fire() { block() }
}

/// The ring drawn in the settings window: hovering highlights a bubble, clicking opens its menu.
final class EditorRingView: RingView {
    var onClick: ((Int, NSPoint) -> Void)?

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func mouseMoved(with e: NSEvent) {
        let h = bubble(at: convert(e.locationInWindow, from: nil))
        if h != hovered { hovered = h; needsDisplay = true }
    }
    override func mouseExited(with e: NSEvent) { hovered = nil; needsDisplay = true }
    override func mouseDown(with e: NSEvent) {
        let p = convert(e.locationInWindow, from: nil)
        if let i = bubble(at: p) { onClick?(i, bubbleCenter(i)) }
    }
}

/// "Customize Ring…": pick what each of the eight bubbles does.
final class RingEditor: NSObject {
    unowned let app: AppController
    private var window: NSWindow?
    private let ring = EditorRingView(frame: NSRect(x: 0, y: 0, width: 640, height: 380))
    private let labelsBox = NSButton(checkboxWithTitle: "Show names around the ring", target: nil, action: nil)
    private let aiPopup = NSPopUpButton()

    init(app: AppController) { self.app = app }

    func show() {
        if window == nil { build() }
        refresh()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func build() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 500),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "Customize Actions Ring"
        w.isReleasedWhenClosed = false
        let root = NSView(frame: w.contentRect(forFrameRect: w.frame))

        let hint = NSTextField(labelWithString: "Click a bubble to choose what it does. Slots go clockwise from the top.")
        hint.textColor = .secondaryLabelColor
        hint.alignment = .center
        hint.frame = NSRect(x: 20, y: 460, width: 600, height: 20)
        root.addSubview(hint)

        ring.frame = NSRect(x: 0, y: 72, width: 640, height: 380)
        ring.onClick = { [weak self] i, p in self?.openMenu(slot: i, at: p) }
        root.addSubview(ring)

        labelsBox.target = self
        labelsBox.action = #selector(toggleLabels)
        labelsBox.frame = NSRect(x: 24, y: 24, width: 230, height: 22)
        root.addSubview(labelsBox)

        let aiLabel = NSTextField(labelWithString: "AI actions use:")
        aiLabel.frame = NSRect(x: 270, y: 26, width: 100, height: 18)
        root.addSubview(aiLabel)
        aiPopup.addItems(withTitles: AISite.all.map(\.name))
        aiPopup.target = self
        aiPopup.action = #selector(pickAI)
        aiPopup.frame = NSRect(x: 370, y: 20, width: 140, height: 28)
        root.addSubview(aiPopup)

        let done = NSButton(title: "Done", target: self, action: #selector(closeWindow))
        done.keyEquivalent = "\r"
        done.frame = NSRect(x: 536, y: 18, width: 84, height: 32)
        root.addSubview(done)

        w.contentView = root
        w.center()
        window = w
    }

    private func refresh() {
        ring.items = app.config.ring
        ring.showLabels = true
        ring.needsDisplay = true
        labelsBox.state = app.config.labels ? .on : .off
        aiPopup.selectItem(withTitle: app.config.aiSite.name)
    }

    private func setSlot(_ i: Int, _ item: RingItem) {
        var c = app.config
        guard c.ring.indices.contains(i) else { return }
        c.ring[i] = item
        app.save(c)
        refresh()
    }

    @objc private func toggleLabels() {
        var c = app.config
        c.showLabels = labelsBox.state == .on
        app.save(c)
    }

    @objc private func pickAI() {
        var c = app.config
        c.ai = AISite.all[max(0, aiPopup.indexOfSelectedItem)].id
        app.save(c)
    }

    @objc private func closeWindow() { window?.close() }

    // MARK: the menu for one bubble

    private func openMenu(slot i: Int, at p: NSPoint) {
        let current = app.config.ring[i]
        let menu = NSMenu()
        for group in Presets.groups {
            menu.addItem(NSMenuItem.sectionHeader(title: group))
            for preset in Presets.all where preset.group == group {
                let it = preset.item
                let img: NSImage?
                if let name = it.icon {
                    img = NSImage(systemSymbolName: name, accessibilityDescription: nil)
                } else {
                    img = ringIcon(it, size: 9, color: .labelColor)
                    img?.size = NSSize(width: 16, height: 16)
                }
                menu.addItem(BlockMenuItem(it.name, image: img, on: it == current) { [weak self] in self?.setSlot(i, it) })
            }
            if group == "Apps" {
                menu.addItem(BlockMenuItem("Choose Another App…") { [weak self] in self?.chooseApp(slot: i) })
            }
        }
        menu.addItem(.separator())
        menu.addItem(BlockMenuItem("Web Page…") { [weak self] in self?.askWebPage(slot: i) })
        menu.addItem(BlockMenuItem("Keyboard Shortcut…") { [weak self] in self?.askShortcut(slot: i) })
        menu.popUp(positioning: nil, at: NSPoint(x: p.x + 20, y: p.y), in: ring)
    }

    private func chooseApp(slot i: Int) {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.prompt = "Add to Ring"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        setSlot(i, RingItem(name: name, icon: nil, action: Action("open", url.path)))
    }

    private func ask(_ title: String, fields: [(String, String)]) -> [String]? {
        let a = NSAlert()
        a.messageText = title
        a.addButton(withTitle: "Add")
        a.addButton(withTitle: "Cancel")
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        var inputs: [NSTextField] = []
        for (label, placeholder) in fields {
            let l = NSTextField(labelWithString: label)
            let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
            f.placeholderString = placeholder
            f.widthAnchor.constraint(equalToConstant: 280).isActive = true
            stack.addArrangedSubview(l)
            stack.addArrangedSubview(f)
            inputs.append(f)
        }
        stack.frame = NSRect(x: 0, y: 0, width: 280, height: CGFloat(fields.count) * 52)
        a.accessoryView = stack
        a.window.initialFirstResponder = inputs.first
        guard a.runModal() == .alertFirstButtonReturn else { return nil }
        return inputs.map { $0.stringValue.trimmingCharacters(in: .whitespaces) }
    }

    private func askWebPage(slot i: Int) {
        guard let v = ask("Add a web page", fields: [("Name", "YouTube"), ("Address", "https://www.youtube.com")]),
              !v[0].isEmpty, !v[1].isEmpty else { return }
        let url = v[1].contains("://") ? v[1] : "https://" + v[1]
        setSlot(i, RingItem(name: v[0], icon: "globe", action: Action("url", url)))
    }

    private func askShortcut(slot i: Int) {
        guard let v = ask("Add a keyboard shortcut",
                          fields: [("Name", "New Tab"), ("Shortcut", "cmd+t   (cmd, shift, ctrl, opt + a key)")]),
              !v[0].isEmpty else { return }
        guard Keys.parse(v[1]) != nil else {
            app.alert("Halo doesn't understand that shortcut", "Write it like cmd+shift+t or ctrl+opt+left.")
            return
        }
        setSlot(i, RingItem(name: v[0], icon: "command", action: Action("hotkey", v[1].lowercased())))
    }
}
