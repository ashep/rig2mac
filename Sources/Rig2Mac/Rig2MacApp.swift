import AppKit
import SwiftUI

@main
struct Rig2MacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: ScopeModel

    init() {
        LegacyDefaults.migrate()
        _model = State(initialValue: ScopeModel())
    }

    var body: some Scene {
        Window("Rig2Mac", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 1100, minHeight: 700)
        }
        .defaultSize(width: 1400, height: 860)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Rig2Mac") { AboutPanel.show() }
            }
            CommandMenu("Scope") {
                Button(model.isRunning ? "Stop" : "Run") { model.runStop() }
                    .keyboardShortcut("r")
                    .disabled(!model.isConnected)
                Button("Single") { model.single() }
                    .keyboardShortcut("t")
                    .disabled(!model.isConnected)
                Button("Auto Scale") { model.autoScale() }
                    .disabled(!model.isConnected)
                Divider()
                Button("Save Data (CSV)…") { model.exportCSV() }
                    .keyboardShortcut("e")
                    .disabled(model.waveforms.isEmpty)
                Button("Save Image (PNG)…") { model.exportPNG() }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(model.waveforms.isEmpty)
                Button("Copy Image") { model.copyImage() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(model.waveforms.isEmpty)
                Divider()
                Button("Disconnect") { model.disconnect() }
                    .disabled(!model.isActive)
            }
        }
    }
}

/// The standard About panel with the author and a link to the GitHub repository.
enum AboutPanel {
    static let repository = URL(string: "https://github.com/ashep/rig2mac")!

    static func show() {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let base: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: style,
        ]
        let credits = NSMutableAttributedString(string: "Created by Oleksandr Shepetko\n\n", attributes: base)
        var link = base
        link[.link] = repository
        credits.append(NSAttributedString(string: "github.com/ashep/rig2mac", attributes: link))
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApp.activate(ignoringOtherApps: true)
    }
}

/// Settings saved by versions up to 1.1.0, which used the bundle id `local.rig2mac`.
/// Copied once into the current defaults. The sandboxed App Store build cannot see the old
/// domain, so there it finds nothing and starts with fresh settings.
enum LegacyDefaults {
    static let domain = "local.rig2mac"
    static let keys = ["scopeHost", "cursors", "channelNames"]
    private static let doneKey = "migratedFromLocalRig2mac"

    static func migrate() {
        let current = UserDefaults.standard
        guard !current.bool(forKey: doneKey) else { return }
        current.set(true, forKey: doneKey)
        guard let old = UserDefaults(suiteName: domain) else { return }
        for key in keys where current.object(forKey: key) == nil {
            if let value = old.object(forKey: key) { current.set(value, forKey: key) }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched via `swift run`, without an .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
