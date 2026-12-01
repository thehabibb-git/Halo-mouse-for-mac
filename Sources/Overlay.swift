import Cocoa

/// A borderless floating panel that never takes focus from the app you're working in.
final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    convenience init(size: NSSize) {
        self.init(contentRect: NSRect(origin: .zero, size: size),
                  styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
    }

    func fadeIn() {
        alphaValue = 0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.09
            self.animator().alphaValue = 1
        }
    }
}

func screenFor(_ p: NSPoint) -> NSScreen {
    NSScreen.screens.first { NSMouseInRect(p, $0.frame, false) } ?? NSScreen.main ?? NSScreen.screens[0]
}

func symbol(_ name: String, size: CGFloat, color: NSColor, weight: NSFont.Weight = .medium) -> NSImage? {
    let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        ?? NSImage(systemSymbolName: "questionmark.circle", accessibilityDescription: nil)
    let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
    return img?.withSymbolConfiguration(cfg)
}

func drawImage(_ img: NSImage, centeredAt p: NSPoint) {
    let s = img.size
    img.draw(in: NSRect(x: p.x - s.width / 2, y: p.y - s.height / 2, width: s.width, height: s.height),
             from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}

func drawText(_ s: String, in rect: NSRect, font: NSFont, color: NSColor,
              align: NSTextAlignment = .left, oneLine: Bool = true, vCenter: Bool = true) {
    let para = NSMutableParagraphStyle()
    para.alignment = align
    para.lineBreakMode = oneLine ? .byTruncatingTail : .byWordWrapping
    let str = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: para])
    var r = rect
    if vCenter {
        let h = str.boundingRect(with: rect.size, options: [.usesLineFragmentOrigin]).height
        r = NSRect(x: rect.minX, y: rect.midY - h / 2, width: rect.width, height: h)
    }
    str.draw(with: r, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
}
