import Cocoa

let app = NSApplication.shared
let args = CommandLine.arguments

if args.contains("--selftest") {
    // Optional: --config <file> also checks a settings file (every action, shortcut, icon and app in it).
    let file = args.firstIndex(of: "--config").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
    exit(SelfTest.run(config: file.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }))
}
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
    Snapshot.run(to: URL(fileURLWithPath: args[i + 1]))
    exit(0)
}

let controller = AppController()
app.delegate = controller
app.setActivationPolicy(.accessory)
app.run()
