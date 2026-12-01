import Cocoa
import ApplicationServices
import ServiceManagement

func haloLog(_ s: String) {
    let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Halo.log")
    let line = "\(ISO8601DateFormatter().string(from: Date())) \(s)\n"
    if let h = try? FileHandle(forWritingTo: url) {
        h.seekToEndOfFile()
        h.write(line.data(using: .utf8)!)
        try? h.close()
    } else {
        try? line.write(to: url, atomically: true, encoding: .utf8)
    }
}

final class AppController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var config = HaloConfig.defaults
    let tap = EventTap()
    let ring = ActionsRing()
    var store: ClipboardStore!
    var picker: ClipboardPicker!
    var statusItem: NSStatusItem!
    var enabled = true
    var tapRunning = false
    lazy var editor = RingEditor(app: self)

    private var buttonMap: [Int: Action] = [:]
    private var keyMap: [(KeyCombo, Action)] = []
    private var pressedButtons = Set<Int>()
    private var pendingUps = Set<UInt32>()
    private var axTimer: Timer?

    static var supportDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Halo")
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        store = ClipboardStore(dir: Self.supportDir)
        picker = ClipboardPicker(store: store)
        loadConfig(showErrors: true)
        store.start()
        ring.onAction = { [weak self] in self?.run($0, trigger: nil) }
        tap.handler = { [weak self] t, e in self?.handle(t, e) ?? false }
        setupStatusItem()
        startTapWhenTrusted()
        haloLog("started")
    }

    // MARK: config

    func loadConfig(showErrors: Bool) {
        do {
            config = try ConfigStore.load()
        } catch {
            haloLog("config error: \(error)")
            if showErrors { alert("Halo couldn't read its settings file", "\(ConfigStore.url.path)\n\n\(error)") }
        }
        buttonMap = Dictionary(config.buttons.map { ($0.button, $0.action) }, uniquingKeysWith: { _, b in b })
        keyMap = config.keys.compactMap { k in Keys.parse(k.hotkey).map { ($0, k.action) } }
        store.maxItems = max(1, config.clipboard.maxItems)
        picker.pasteOnSelect = config.clipboard.pasteOnSelect
    }

    // MARK: permissions

    func startTapWhenTrusted() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if AXIsProcessTrustedWithOptions(opts), tap.start() {
            tapRunning = true
            haloLog("event tap running")
            return
        }
        haloLog("waiting for Accessibility permission")
        let t = Timer(timeInterval: 1.5, repeats: true) { [weak self] t in
            guard let self, AXIsProcessTrusted(), self.tap.start() else { return }
            self.tapRunning = true
            t.invalidate()
            haloLog("event tap running")
        }
        RunLoop.main.add(t, forMode: .common)
        axTimer = t
    }

    // MARK: events

    func handle(_ type: CGEventType, _ e: CGEvent) -> Bool {
        let button = Int(e.getIntegerValueField(.mouseEventButtonNumber))
        switch type {
        case .otherMouseUp:
            guard pressedButtons.remove(button) != nil else { return false }
            if ring.isVisible, ring.triggerButton == button { ring.triggerReleased() }
            return true
        case .leftMouseUp, .rightMouseUp:
            return pendingUps.remove(type.rawValue) != nil
        default:
            break
        }

        var swallow = false
        if picker.isVisible {
            swallow = picker.handle(type, e)
        } else if ring.isVisible {
            swallow = ring.handle(type, e)
        } else if enabled {
            switch type {
            case .otherMouseDown:
                if let a = buttonMap[button] {
                    swallow = true
                    DispatchQueue.main.async { self.run(a, trigger: button) }
                }
            case .keyDown:
                if e.getIntegerValueField(.keyboardEventAutorepeat) == 0,
                   let match = keyMap.first(where: { Keys.matches($0.0, e) }) {
                    swallow = true
                    DispatchQueue.main.async { self.run(match.1, trigger: nil) }
                }
            default:
                break
            }
        }

        if swallow {
            switch type {
            case .leftMouseDown: pendingUps.insert(CGEventType.leftMouseUp.rawValue)
            case .rightMouseDown: pendingUps.insert(CGEventType.rightMouseUp.rawValue)
            case .otherMouseDown: pressedButtons.insert(button)
            default: break
            }
        }
        return swallow
    }

    // MARK: actions

    func run(_ a: Action, trigger: Int?) {
        let v = a.value ?? ""
        switch a.type {
        case "ring":
            picker.close()
            ring.show(config.ring, labels: config.labels, trigger: trigger,
                      held: trigger.map { pressedButtons.contains($0) } ?? false)
        case "clipboard":
            ring.close()
            picker.show()
        case "hotkey":
            if let c = Keys.parse(v) { Keys.post(c) } else { haloLog("bad hotkey: \(v)") }
        case "media":
            Keys.postMedia(v)
        case "url":
            if let u = URL(string: v) { NSWorkspace.shared.open(u) }
        case "open":
            if v.hasPrefix("/") || v.hasPrefix("~") {
                NSWorkspace.shared.open(URL(fileURLWithPath: (v as NSString).expandingTildeInPath))
            } else {
                launch("/usr/bin/open", ["-a", v])
            }
        case "command":
            launch("/bin/zsh", ["-c", v])
        case "ask":
            askAI(prompt: v)
        default:
            break
        }
    }

    /// Copies the selected text (if any) and opens the AI site with the prompt and that text filled in.
    func askAI(prompt: String) {
        let pb = NSPasteboard.general
        let before = pb.changeCount
        if let c = Keys.parse("cmd+c") { Keys.post(c) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            let selected = pb.changeCount != before ? (pb.string(forType: .string) ?? "") : ""
            var q = prompt
            if !selected.isEmpty { q = q.isEmpty ? selected : q + "\n\n" + selected }
            let site = self.config.aiSite
            var allowed = CharacterSet.alphanumerics
            allowed.insert(charactersIn: "-._~")
            let encoded = String(q.prefix(6000)).addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            if let url = URL(string: q.isEmpty ? site.home : site.ask + encoded) { NSWorkspace.shared.open(url) }
        }
    }

    func save(_ c: HaloConfig) {
        do { try ConfigStore.write(c) } catch { alert("Couldn't save settings", "\(error)") }
        loadConfig(showErrors: true)
    }

    private func launch(_ exe: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        do { try p.run() } catch { haloLog("could not run \(exe) \(args): \(error)") }
    }

    // MARK: menu bar

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let img = NSImage(systemSymbolName: "circle.circle", accessibilityDescription: "Halo")
        img?.isTemplate = true
        statusItem.button?.image = img
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ sel: Selector?, on: Bool = false) {
            let item = NSMenuItem(title: title, action: sel, keyEquivalent: "")
            item.target = self
            item.state = on ? .on : .off
            menu.addItem(item)
        }
        if !tapRunning {
            add("⚠︎ Allow Halo in Accessibility settings…", #selector(openAccessibility))
            menu.addItem(.separator())
        }
        add("Show Actions Ring", #selector(menuRing))
        add("Customize Ring…", #selector(menuCustomize))
        add("Clipboard History  (⌃⌘V)", #selector(menuClipboard))
        menu.addItem(.separator())
        add("Mouse Buttons On", #selector(toggleEnabled), on: enabled)
        add("Open at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        add("Edit Settings File…", #selector(editConfig))
        add("Reload Settings", #selector(reloadConfig))
        add("Clear Clipboard History", #selector(clearHistory))
        menu.addItem(.separator())
        add("Quit Halo", #selector(quit))
    }

    @objc func menuRing() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            self.ring.show(self.config.ring, labels: self.config.labels, trigger: nil, held: false)
        }
    }
    @objc func menuCustomize() { editor.show() }
    @objc func menuClipboard() { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.picker.show() } }
    @objc func toggleEnabled() { enabled.toggle() }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { alert("Couldn't change Open at Login", "\(error)") }
    }
    @objc func editConfig() { launch("/usr/bin/open", ["-t", ConfigStore.url.path]) }
    @objc func reloadConfig() { loadConfig(showErrors: true) }
    @objc func clearHistory() { store.clear() }
    @objc func openAccessibility() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    @objc func quit() { NSApp.terminate(nil) }

    func alert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }
}
