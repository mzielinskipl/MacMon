import AppKit
import SwiftUI

/// Borderless, draggable floating panel that shows the stats like a desktop widget.
@MainActor
final class WidgetPanelController {
    private let app: AppDelegate
    private var panel: NSPanel?
    private var moveObserver: NSObjectProtocol?

    private static let originKey = "widgetOrigin"
    private static let cornerRadius: CGFloat = 18

    init(app: AppDelegate) {
        self.app = app
    }

    func show() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        applyLevel()
        panel.orderFrontRegardless()
    }

    func hide() {
        panel?.orderOut(nil)
    }

    func applyLevel() {
        guard let panel else { return }
        if app.settings.keepOnTop {
            panel.level = .floating
        } else {
            // Just above the desktop icons, below every normal window.
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        }
    }

    private func makePanel() -> NSPanel {
        let hosting = DraggableHostingView(rootView: WidgetView(app: app))
        let size = hosting.fittingSize

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        let effect = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = Self.roundedMask(radius: Self.cornerRadius)

        hosting.frame = effect.bounds
        hosting.autoresizingMask = [.width, .height]
        effect.addSubview(hosting)
        panel.contentView = effect

        panel.setFrameOrigin(savedOrigin(for: size) ?? defaultOrigin(for: size))

        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: .main
        ) { [weak panel] _ in
            MainActor.assumeIsolated {
                guard let origin = panel?.frame.origin else { return }
                UserDefaults.standard.set(NSStringFromPoint(origin), forKey: Self.originKey)
            }
        }
        return panel
    }

    private func savedOrigin(for size: NSSize) -> NSPoint? {
        guard let s = UserDefaults.standard.string(forKey: Self.originKey) else { return nil }
        let origin = NSPointFromString(s)
        let frame = NSRect(origin: origin, size: size)
        // Ignore a saved spot that is no longer on any screen (e.g. an unplugged display).
        let visible = NSScreen.screens.contains { $0.visibleFrame.intersects(frame) }
        return visible ? origin : nil
    }

    private func defaultOrigin(for size: NSSize) -> NSPoint {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSPoint(x: screen.maxX - size.width - 20, y: screen.maxY - size.height - 20)
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

/// Lets the user drag the widget from anywhere on it.
private final class DraggableHostingView<Content: View>: NSHostingView<Content> {
    override var mouseDownCanMoveWindow: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct WidgetView: View {
    let app: AppDelegate

    var body: some View {
        StatsView(monitor: app.monitor)
            .padding(16)
            .frame(width: 260)
            .contentShape(Rectangle())
            .contextMenu {
                Toggle("Keep above windows", isOn: Binding(
                    get: { app.settings.keepOnTop },
                    set: { app.setKeepOnTop($0) }))
                Button("Hide widget") { app.setWidgetVisible(false) }
                Divider()
                Button("Quit MacMon") { NSApp.terminate(nil) }
            }
    }
}
