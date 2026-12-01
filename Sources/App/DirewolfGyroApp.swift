import AppKit
import SwiftUI

@main
struct DirewolfGyroApp: App {
    @StateObject private var session = GyroSession()
    @Environment(\.openWindow) private var openWindow

    private static let disconnectedIcon: NSImage = {
        let base = NSImage(systemSymbolName: "gamecontroller", accessibilityDescription: nil)!
        let icon = NSImage(size: base.size, flipped: false) { rect in
            base.draw(in: rect)
            let slash = NSBezierPath()
            slash.move(to: CGPoint(x: rect.width * 0.24, y: rect.height * 0.88))
            slash.line(to: CGPoint(x: rect.width * 0.77, y: rect.height * 0.12))
            slash.lineWidth = 1.4
            NSColor.black.setStroke()
            slash.stroke()
            return true
        }
        icon.isTemplate = true
        return icon
    }()

    var body: some Scene {
        Window("Direwolf Gyro", id: "settings") {
            VStack(alignment: .leading, spacing: 16) {
                Toggle("Гироскоп в мышь", isOn: Binding(get: { session.enabled }, set: session.setEnabled))
                    .toggleStyle(.switch)
                    .disabled(session.stopping)
                    .font(.headline)
                Text(session.status)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
                HStack {
                    Text("Чувствительность")
                    Spacer()
                    Text("\(Int(session.sensitivity))%").monospacedDigit()
                }
                Slider(value: $session.sensitivity, in: 25...300, step: 5)
                    .accessibilityLabel("Чувствительность")
                HStack {
                    Text("M2 · гироскоп    M1 · ЛКМ")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Сбросить") { session.sensitivity = 100 }
                        .disabled(session.sensitivity == 100)
                }
                .font(.callout)
            }
            .padding(22)
            .frame(width: 370)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                session.stop()
            }
        }
        .windowResizability(.contentSize)

        MenuBarExtra {
            Text(session.menuTitle)
            Toggle("Гироскоп в мышь", isOn: Binding(get: { session.enabled }, set: session.setEnabled))
                .disabled(session.stopping)
            Divider()
            Button("Настройки…") {
                openWindow(id: "settings")
                NSApp.activate(ignoringOtherApps: true)
            }
            Button("Выйти из Direwolf Gyro") {
                session.stop()
                NSApp.terminate(nil)
            }
        } label: {
            Group {
                if session.controllerConnected {
                    Image(systemName: session.mouseReady ? "gamecontroller.fill" : "gamecontroller")
                } else {
                    Image(nsImage: Self.disconnectedIcon)
                }
            }
            .accessibilityLabel(session.menuTitle)
        }
    }
}
