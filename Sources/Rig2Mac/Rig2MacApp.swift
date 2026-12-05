import AppKit
import SwiftUI

@main
struct Rig2MacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = ScopeModel()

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

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched via `swift run`, without an .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
