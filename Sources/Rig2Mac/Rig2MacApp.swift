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

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched via `swift run`, without an .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
