import Cocoa

/// `Halo --selftest`: checks the parts that don't need the screen or permissions.
enum SelfTest {
    static func run(config: URL? = nil) -> Int32 {
        var fails = 0
        func check(_ ok: Bool, _ name: String) {
            print(ok ? "PASS" : "FAIL", name)
            if !ok { fails += 1 }
        }

        // Hotkeys
        let c = Keys.parse("cmd+shift+c")
        check(c?.code == 8 && c?.flags == [.maskCommand, .maskShift], "parse cmd+shift+c")
        check(Keys.parse("ctrl+right")?.code == 124, "parse ctrl+right")
        check(Keys.parse("cmd+space")?.code == 49, "parse cmd+space")
        check(Keys.parse("cmd+nonsense") == nil, "reject unknown key")

        // Ring slots: 8 slots, slot 0 at the top, clockwise
        let n = 8
        check(RingView.index(forAngle: .pi / 2, count: n) == 0, "top -> slot 0")
        check(RingView.index(forAngle: 0, count: n) == 2, "right -> slot 2")
        check(RingView.index(forAngle: -.pi / 2, count: n) == 4, "bottom -> slot 4")
        check(RingView.index(forAngle: .pi, count: n) == 6, "left -> slot 6")
        check(RingView.index(forAngle: .pi / 4, count: n) == 1, "upper-right -> slot 1")

        // Settings file round trip, and the real one on disk if there is one
        if let d = try? JSONEncoder().encode(HaloConfig.defaults),
           let back = try? JSONDecoder().decode(HaloConfig.self, from: d) {
            check(back.ring.count == 8 && back.buttons.count == 3, "default settings round trip")
        } else { check(false, "default settings round trip") }
        for p in Presets.all {
            if let icon = p.item.icon {
                check(NSImage(systemSymbolName: icon, accessibilityDescription: nil) != nil, "icon \(icon) exists")
            } else {
                check(appURL(p.item.action.value) != nil, "app \(p.item.name) found")
            }
            if p.item.action.type == "hotkey" { check(Keys.parse(p.item.action.value ?? "") != nil, "shortcut for \(p.item.name)") }
        }
        let old = #"{"buttons":[],"keys":[],"clipboard":{"maxItems":5,"pasteOnSelect":true},"ring":[{"name":"X","icon":"star","action":{"type":"none"}}]}"#
        check((try? JSONDecoder().decode(HaloConfig.self, from: Data(old.utf8)))?.labels == true, "older settings files still load")

        // Clipboard history on a private pasteboard and a temp folder
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("halo-test-\(UUID().uuidString)")
        let pb = NSPasteboard(name: NSPasteboard.Name("halo-test-\(UUID().uuidString)"))
        let store = ClipboardStore(dir: tmp, pasteboard: pb)
        store.maxItems = 3
        func copy(_ s: String) { pb.clearContents(); pb.setString(s, forType: .string); store.poll() }
        copy("one"); copy("two"); copy("one")
        check(store.items.map { $0.text ?? "" } == ["one", "two"], "dedupe moves repeat to top")
        pb.clearContents()
        pb.setString("secret", forType: .string)
        pb.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        store.poll()
        check(!store.items.contains { $0.text == "secret" }, "skips password-manager copies")
        copy("three"); copy("four")
        check(store.items.count == 3 && store.items.first?.text == "four", "keeps only maxItems")
        let img = NSImage(size: NSSize(width: 20, height: 10))
        img.lockFocus(); NSColor.red.setFill(); NSRect(x: 0, y: 0, width: 20, height: 10).fill(); img.unlockFocus()
        pb.clearContents(); pb.writeObjects([img]); store.poll()
        check(store.items.first?.kind == "image" && (store.items.first?.width ?? 0) >= 20, "captures images (\(store.items.first?.kind ?? "-") \(store.items.first?.width ?? 0)px)")
        pb.clearContents(); pb.writeObjects([URL(fileURLWithPath: "/Applications") as NSURL]); store.poll()
        check(store.items.first?.kind == "files", "captures copied files")
        if let t = store.items.first(where: { $0.kind == "text" }) {
            store.restore(t)
            check(pb.string(forType: .string) == t.text, "restore puts text back")
        }
        let reloaded = ClipboardStore(dir: tmp, pasteboard: pb)
        check(reloaded.items.count == store.items.count, "history survives restart")
        try? FileManager.default.removeItem(at: tmp)
        pb.releaseGlobally()

        if let file = config { checkSettings(file, check) }

        print(fails == 0 ? "ALL PASS" : "\(fails) FAILED")
        return fails == 0 ? 0 : 1
    }
}

extension SelfTest {
    static let actionTypes: Set<String> = ["hotkey", "media", "open", "url", "command", "ask", "clipboard", "ring", "none"]
    static let mediaKeys: Set<String> = ["play", "next", "previous", "volumeUp", "volumeDown", "mute"]

    /// Checks one settings file: it loads, and every action in it can actually run on this Mac.
    static func checkSettings(_ file: URL, _ check: (Bool, String) -> Void) {
        guard let c = try? ConfigStore.load(from: file) else {
            check(false, "settings file loads: \(file.lastPathComponent)")
            return
        }
        check(true, "settings file loads: \(file.lastPathComponent)")
        check(c.ring.count == 8, "ring has 8 bubbles")
        check(c.ai == nil || AISite.all.contains { $0.id == c.ai }, "AI site is known")
        let actions = c.ring.map { ($0.name, $0.action) } + c.buttons.map { ("button \($0.button)", $0.action) }
            + c.keys.map { ($0.hotkey, $0.action) }
        for k in c.keys { check(Keys.parse(k.hotkey) != nil, "shortcut \(k.hotkey) is valid") }
        for (name, a) in actions {
            let v = a.value ?? ""
            var ok = actionTypes.contains(a.type)
            switch a.type {
            case "hotkey": ok = Keys.parse(v) != nil
            case "media": ok = mediaKeys.contains(v)
            case "url": ok = URL(string: v)?.scheme != nil
            case "open":
                ok = v.hasPrefix("/") || v.hasPrefix("~")
                    ? FileManager.default.fileExists(atPath: (v as NSString).expandingTildeInPath)
                    : appURL(v) != nil
            default: break
            }
            check(ok, "\(name): \(a.type) \(v)")
        }
        for item in c.ring {
            if let icon = item.icon { check(NSImage(systemSymbolName: icon, accessibilityDescription: nil) != nil, "\(item.name) icon \(icon)") }
        }
    }
}

/// `Halo --snapshot <folder>`: renders the ring and the clipboard list to PNGs for a visual check.
enum Snapshot {
    static func run(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        // Bubbles only, no name cards: the icons speak for themselves.
        let ring = RingView(frame: NSRect(x: 0, y: 0, width: 360, height: 360))
        var items = HaloConfig.defaults.ring
        items[5] = Presets.named("Finder")
        ring.items = items
        ring.showLabels = false
        ring.hovered = 3
        for (name, look) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            ring.appearance = NSAppearance(named: look)
            save(ring, backdrop: true, to: dir.appendingPathComponent("ring-\(name).png"))
        }

        let pv = PickerView(frame: NSRect(x: 0, y: 0, width: PickerView.width, height: PickerView.height(rows: 5)))
        func item(_ kind: String, _ text: String?, files: [String]? = nil, ago: Double) -> ClipboardStore.Item {
            ClipboardStore.Item(kind: kind, text: text, files: files, date: Date().addingTimeInterval(-ago),
                                width: kind == "image" ? 1440 : nil, height: kind == "image" ? 900 : nil)
        }
        pv.items = [
            item("text", "Team sync moved to 3pm, room 4B", ago: 5),
            item("text", "https://docs.northwind.example/handbook/onboarding/first-week/checklist-for-new-starters", ago: 300),
            item("image", nil, ago: 1800),
            item("files", nil, files: ["/Applications/Safari.app", "/Applications/Mail.app"], ago: 7200),
            item("text", "Line one\nLine two\nLine three", ago: 90000),
        ]
        pv.selected = 1
        pv.paintBackdrop = true
        for (name, look) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            pv.appearance = NSAppearance(named: look)
            save(pv, backdrop: true, to: dir.appendingPathComponent("clipboard-\(name).png"))
        }
    }

    static func save(_ v: NSView, backdrop: Bool, to url: URL) {
        let pad: CGFloat = 40
        let size = NSSize(width: v.bounds.width + pad * 2, height: v.bounds.height + pad * 2)
        let layer = NSImage(size: v.bounds.size, flipped: v.isFlipped) { _ in
            v.effectiveAppearance.performAsCurrentDrawingAppearance { v.draw(v.bounds) }
            return true
        }
        let out = NSImage(size: size, flipped: false) { r in
            if backdrop {
                NSGradient(starting: NSColor(calibratedRed: 0.55, green: 0.66, blue: 0.82, alpha: 1),
                           ending: NSColor(calibratedRed: 0.93, green: 0.90, blue: 0.86, alpha: 1))?
                    .draw(in: r, angle: -60)
            }
            layer.draw(in: NSRect(x: pad, y: pad, width: v.bounds.width, height: v.bounds.height))
            return true
        }
        guard let cg = out.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        let rep = NSBitmapImageRep(cgImage: cg)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
            print("wrote", url.path)
        }
    }
}
