import Foundation

/// One thing Halo can do. `type` is one of:
/// hotkey (value "cmd+shift+4"), media (play, next, previous, volumeUp, volumeDown, mute),
/// open (an app name like "Notes", or a path like "~/Downloads" or "/Applications/Foo.app"),
/// url, command (a shell command), ask (send the selected text to your AI site, after the prompt in value),
/// clipboard (the clipboard history), ring (the actions ring), none.
struct Action: Codable, Equatable {
    var type: String
    var value: String?
    init(_ type: String, _ value: String? = nil) { self.type = type; self.value = value }
}

struct RingItem: Codable, Equatable {
    var name: String
    var icon: String?         // an SF Symbol name; leave out for an app to show the app's own icon
    var action: Action
}

struct ButtonBinding: Codable { var button: Int; var action: Action }
struct KeyBinding: Codable { var hotkey: String; var action: Action }
struct ClipboardSettings: Codable { var maxItems: Int; var pasteOnSelect: Bool }

struct HaloConfig: Codable {
    var buttons: [ButtonBinding]
    var keys: [KeyBinding]
    var clipboard: ClipboardSettings
    var ring: [RingItem]
    var showLabels: Bool?     // name cards around the ring (default on)
    var ai: String?           // chatgpt (default), claude or perplexity

    var labels: Bool { showLabels ?? true }
    var aiSite: AISite { AISite.all.first { $0.id == ai } ?? AISite.all[0] }
}

struct AISite {
    var id: String
    var name: String
    var home: String
    var ask: String           // the prompt is appended, URL-encoded
    static let all = [
        AISite(id: "chatgpt", name: "ChatGPT", home: "https://chatgpt.com", ask: "https://chatgpt.com/?q="),
        AISite(id: "claude", name: "Claude", home: "https://claude.ai/new", ask: "https://claude.ai/new?q="),
        AISite(id: "perplexity", name: "Perplexity", home: "https://www.perplexity.ai",
               ask: "https://www.perplexity.ai/search?q="),
    ]
}

enum ConfigStore {
    /// `~/.config/halo`, or the folder in the HALO_CONFIG_DIR environment variable.
    static var dir: URL {
        if let d = ProcessInfo.processInfo.environment["HALO_CONFIG_DIR"], !d.isEmpty {
            return URL(fileURLWithPath: (d as NSString).expandingTildeInPath)
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config/halo")
    }
    static var url: URL { dir.appendingPathComponent("config.json") }

    static func load() throws -> HaloConfig {
        if !FileManager.default.fileExists(atPath: url.path) { try write(.defaults) }
        return try load(from: url)
    }

    static func load(from file: URL) throws -> HaloConfig {
        try JSONDecoder().decode(HaloConfig.self, from: Data(contentsOf: file))
    }

    static func write(_ c: HaloConfig) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        try enc.encode(c).write(to: url, options: .atomic)
    }
}

/// Ready-made actions offered in Customize Ring.
struct Preset {
    var group: String
    var item: RingItem
}

enum Presets {
    private static func p(_ g: String, _ n: String, _ i: String?, _ a: Action) -> Preset {
        Preset(group: g, item: RingItem(name: n, icon: i, action: a))
    }
    private static func hk(_ s: String) -> Action { Action("hotkey", s) }

    static let groups = ["Media", "System", "AI", "Apps"]

    static let all: [Preset] = [
        p("Media", "Play / Pause", "playpause", Action("media", "play")),
        p("Media", "Next Track", "forward.end", Action("media", "next")),
        p("Media", "Previous Track", "backward.end", Action("media", "previous")),
        p("Media", "Volume Up", "speaker.wave.3", Action("media", "volumeUp")),
        p("Media", "Volume Down", "speaker.wave.1", Action("media", "volumeDown")),
        p("Media", "Mute", "speaker.slash", Action("media", "mute")),

        p("System", "Clipboard History", "list.clipboard", Action("clipboard")),
        p("System", "Screenshot", "camera.viewfinder", hk("ctrl+cmd+shift+4")),
        p("System", "Screenshot to File", "camera", hk("cmd+shift+4")),
        p("System", "Emoji", "face.smiling", hk("ctrl+cmd+space")),
        p("System", "Lock Screen", "lock.display", hk("ctrl+cmd+q")),
        p("System", "Mission Control", "rectangle.3.group", hk("ctrl+up")),
        p("System", "Show Desktop", "menubar.dock.rectangle", hk("f11")),
        p("System", "Next Desktop", "arrow.right.square", hk("ctrl+right")),
        p("System", "Previous Desktop", "arrow.left.square", hk("ctrl+left")),
        p("System", "Spotlight", "magnifyingglass", hk("cmd+space")),
        p("System", "Close Window", "xmark.square", hk("cmd+w")),
        p("System", "Downloads", "arrow.down.circle", Action("open", "~/Downloads")),

        p("AI", "Ask AI", "sparkles", Action("ask", "")),
        p("AI", "Summarise", "list.bullet.rectangle", Action("ask", "Summarise this in a few short bullet points:")),
        p("AI", "Explain", "questionmark.bubble", Action("ask", "Explain this simply:")),
        p("AI", "Improve Writing", "wand.and.stars", Action("ask", "Rewrite this so it reads clearly and naturally, keeping the meaning:")),
        p("AI", "Translate", "character.bubble", Action("ask", "Translate this into English:")),
        p("AI", "Open ChatGPT", "bubble.left.and.text.bubble.right", Action("url", "https://chatgpt.com")),
        p("AI", "Open Claude", "asterisk", Action("url", "https://claude.ai/new")),

        p("Apps", "Finder", nil, Action("open", "Finder")),
        p("Apps", "Safari", nil, Action("open", "Safari")),
        p("Apps", "Notes", nil, Action("open", "Notes")),
        p("Apps", "Calculator", nil, Action("open", "Calculator")),
        p("Apps", "Calendar", nil, Action("open", "Calendar")),
        p("Apps", "Mail", nil, Action("open", "Mail")),
        p("Apps", "Terminal", nil, Action("open", "Terminal")),
        p("Apps", "System Settings", nil, Action("open", "System Settings")),
    ]

    static func named(_ n: String) -> RingItem { all.first { $0.item.name == n }!.item }
}

extension HaloConfig {
    static var defaults: HaloConfig {
        HaloConfig(
            buttons: [
                ButtonBinding(button: 3, action: Action("hotkey", "cmd+c")),   // back button
                ButtonBinding(button: 4, action: Action("hotkey", "cmd+v")),   // forward button
                ButtonBinding(button: 2, action: Action("ring")),              // wheel click
            ],
            keys: [KeyBinding(hotkey: "ctrl+cmd+v", action: Action("clipboard"))],
            clipboard: ClipboardSettings(maxItems: 100, pasteOnSelect: true),
            // Clockwise from the top.
            ring: ["Play / Pause", "Next Track", "Screenshot", "Ask AI",
                   "Clipboard History", "Emoji", "Lock Screen", "Previous Track"].map(Presets.named),
            showLabels: true,
            ai: "chatgpt")
    }
}
