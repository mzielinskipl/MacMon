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
            MenuBarLabel(app: app)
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
    var menuBarStyle: MenuBarStyle {
        didSet { UserDefaults.standard.set(menuBarStyle.rawValue, forKey: "menuBarStyle") }
    }

    init() {
        let d = UserDefaults.standard
        d.register(defaults: ["showWidget": true, "keepOnTop": false])
        showWidget = d.bool(forKey: "showWidget")
        keepOnTop = d.bool(forKey: "keepOnTop")
        menuBarStyle = d.string(forKey: "menuBarStyle").flatMap(MenuBarStyle.init(rawValue:)) ?? .default
    }

    /// Kept here rather than in `@State` on `MenuContent`: on the macOS 27 SDK `@State` is a
    /// macro whose plugin ships only with Xcode, so a Command Line Tools build can't expand it.
    private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    private(set) var loginError: String?

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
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

struct MenuContent: View {
    let app: AppDelegate

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StatsView(monitor: app.monitor)
                .padding(14)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Picker("Menu bar", selection: Binding(
                    get: { app.settings.menuBarStyle },
                    set: { app.settings.menuBarStyle = $0 })) {
                    ForEach(MenuBarStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                .pickerStyle(.menu)
                .fixedSize()
                Toggle("Show desktop widget", isOn: Binding(
                    get: { app.settings.showWidget },
                    set: { app.setWidgetVisible($0) }))
                Toggle("Keep widget above windows", isOn: Binding(
                    get: { app.settings.keepOnTop },
                    set: { app.setKeepOnTop($0) }))
                    .disabled(!app.settings.showWidget)
                Toggle("Launch at login", isOn: Binding(
                    get: { app.settings.launchAtLogin },
                    set: { app.settings.setLaunchAtLogin($0) }))
                if let loginError = app.settings.loginError {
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
}
