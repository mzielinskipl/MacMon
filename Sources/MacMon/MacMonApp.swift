import AppKit
import Observation
import ServiceManagement
import SwiftUI

@main
@MainActor
enum Entry {
    static func main() {
        if CommandLine.arguments.contains("--dump") {
            dumpStats()
            return
        }
        if CommandLine.arguments.contains("--remove-login-item") {
            removeLoginItem()
            return
        }
        MacMonApp.main()
    }

    /// `MacMon --remove-login-item` takes the app off the login items; used by `make uninstall`.
    private static func removeLoginItem() {
        let service = SMAppService.mainApp
        guard service.status == .enabled || service.status == .requiresApproval else { return }
        do {
            try service.unregister()
            print("Removed MacMon from login items")
        } catch {
            print("Could not remove the login item: \(error.localizedDescription)")
        }
    }

    /// `MacMon --dump` prints one reading and exits; handy for checking the numbers.
    private static func dumpStats() {
        let a = SystemReader.cpuTicks()
        Thread.sleep(forTimeInterval: 1)
        let b = SystemReader.cpuTicks()
        if let a, let b {
            let u = SystemReader.usage(from: a, to: b)
            print("CPU     \(Fmt.pct(u.user + u.system)) (user \(Fmt.pct(u.user)), system \(Fmt.pct(u.system)))")
        }
        if let m = SystemReader.memory() {
            print("Memory  \(Fmt.mem(m.used)) / \(Fmt.mem(m.total)) (app \(Fmt.mem(m.app)), wired \(Fmt.mem(m.wired)), compressed \(Fmt.mem(m.compressed)), swap \(Fmt.mem(m.swapUsed)))")
        }
        if let d = SystemReader.disk() {
            print("Disk    \(Fmt.disk(d.used)) / \(Fmt.disk(d.total)) (\(Fmt.disk(d.available)) available)")
        }
    }
}

struct MacMonApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var app

    var body: some Scene {
        MenuBarExtra {
            MenuContent(app: app)
        } label: {
            MenuBarLabel(monitor: app.monitor)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor @Observable
final class Settings {
    var showWidget: Bool {
        didSet { UserDefaults.standard.set(showWidget, forKey: "showWidget") }
    }
    var keepOnTop: Bool {
        didSet { UserDefaults.standard.set(keepOnTop, forKey: "keepOnTop") }
    }

    init() {
        let d = UserDefaults.standard
        d.register(defaults: ["showWidget": true, "keepOnTop": false])
        showWidget = d.bool(forKey: "showWidget")
        keepOnTop = d.bool(forKey: "keepOnTop")
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let monitor = Monitor()
    let settings = Settings()
    private lazy var widget = WidgetPanelController(app: self)

    func applicationDidFinishLaunching(_ notification: Notification) {
        monitor.start()
        if settings.showWidget { widget.show() }
    }

    func setWidgetVisible(_ visible: Bool) {
        settings.showWidget = visible
        if visible { widget.show() } else { widget.hide() }
    }

    func setKeepOnTop(_ onTop: Bool) {
        settings.keepOnTop = onTop
        widget.applyLevel()
    }
}

/// Menu bar item: a mini CPU bar graph plus the current percentage.
///
/// Both are drawn into one fixed-width image. The menu bar ignores SwiftUI font and frame
/// modifiers on a plain Text label, so a text label changes width as the digits change.
struct MenuBarLabel: View {
    let monitor: Monitor

    var body: some View {
        let recent = monitor.cpu.suffix(Self.bars).map(\.total)
        Image(nsImage: Self.render(recent, text: Fmt.pct(monitor.cpuNow?.total ?? 0)))
    }

    private static let bars = 14
    private static let barWidth: CGFloat = 2
    private static let gap: CGFloat = 4
    private static let height: CGFloat = 18
    private static let font = NSFont.monospacedDigitSystemFont(
        ofSize: NSFont.menuBarFont(ofSize: 0).pointSize, weight: .regular)
    /// Room for the widest reading, so the item never resizes.
    private static let textWidth = ceil(("100%" as NSString).size(withAttributes: [.font: font]).width)

    private static func render(_ values: [Double], text: String) -> NSImage {
        let graphWidth = CGFloat(bars) * barWidth
        let size = NSSize(width: graphWidth + gap + textWidth, height: height)
        let padded = Array(repeating: 0, count: max(0, bars - values.count)) + values

        let image = NSImage(size: size, flipped: false) { _ in
            // Graph: baseline plus one bar per second, bottom-aligned.
            let graphHeight: CGFloat = 14
            let baseY = (height - graphHeight) / 2
            NSColor.black.withAlphaComponent(0.25).setFill()
            NSRect(x: 0, y: baseY, width: graphWidth, height: 0.5).fill()
            NSColor.black.setFill()
            for (i, v) in padded.enumerated() {
                let h = max(1, CGFloat(min(max(v, 0), 1)) * graphHeight)
                NSRect(x: CGFloat(i) * barWidth, y: baseY, width: barWidth - 0.5, height: h).fill()
            }

            // Percentage, right-aligned in a fixed-width slot.
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
            let textSize = (text as NSString).size(withAttributes: attrs)
            let origin = NSPoint(x: size.width - textSize.width, y: (height - textSize.height) / 2)
            (text as NSString).draw(at: origin, withAttributes: attrs)
            return true
        }
        image.isTemplate = true
        return image
    }
}

struct MenuContent: View {
    let app: AppDelegate
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StatsView(monitor: app.monitor)
                .padding(14)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Show desktop widget", isOn: Binding(
                    get: { app.settings.showWidget },
                    set: { app.setWidgetVisible($0) }))
                Toggle("Keep widget above windows", isOn: Binding(
                    get: { app.settings.keepOnTop },
                    set: { app.setKeepOnTop($0) }))
                    .disabled(!app.settings.showWidget)
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { setLaunchAtLogin($0) }))
                if let loginError {
                    Text(loginError)
                        .font(.caption2)
                        .foregroundStyle(.red)
                }
                HStack {
                    Spacer()
                    Button("Quit MacMon") { NSApp.terminate(nil) }
                        .keyboardShortcut("q")
                }
            }
            .toggleStyle(.checkbox)
            .padding(14)
        }
        .frame(width: 280)
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
