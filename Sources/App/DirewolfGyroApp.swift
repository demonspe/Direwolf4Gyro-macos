import AppKit
import SwiftUI

@main
struct DirewolfGyroApp: App {
    @StateObject private var session = GyroSession()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Direwolf 4 Gyro Mouse", id: "settings") {
            SettingsView(session: session)
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    session.stop()
                }
        }
        .windowResizability(.contentSize)

        MenuBarExtra {
            Text(session.controllerState.title)
            Toggle("Gyro to Mouse", isOn: Binding(get: { session.enabled }, set: session.setEnabled))
                .disabled(session.stopping)
            Divider()
            Button("Settings…") {
                openWindow(id: "settings")
                NSApp.activate(ignoringOtherApps: true)
            }
            Button("Quit Direwolf 4 Gyro Mouse") {
                session.stop()
                NSApp.terminate(nil)
            }
        } label: {
            session.controllerState.icon
                .accessibilityLabel(session.controllerState.title)
        }
    }
}
