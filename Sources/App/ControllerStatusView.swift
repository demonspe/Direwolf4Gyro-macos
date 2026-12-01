import AppKit
import SwiftUI

enum ControllerState {
    case disconnected, connected, active

    var title: String {
        switch self {
        case .disconnected: "Controller disconnected"
        case .connected: "Controller connected"
        case .active: "Gyro active"
        }
    }

    var color: Color {
        switch self {
        case .disconnected: .red
        case .connected: .blue
        case .active: .green
        }
    }

    var icon: Image {
        switch self {
        case .disconnected: Image(nsImage: Self.disconnectedIcon)
        case .connected: Image(systemName: "gamecontroller")
        case .active: Image(systemName: "gamecontroller.fill")
        }
    }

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
}

struct ControllerStatusView: View {
    let state: ControllerState

    var body: some View {
        HStack(alignment: .center, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Flydigi Direwolf 4")
                    .font(.system(size: 25, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                Label {
                    Text(state.title)
                        .font(.system(size: 12, weight: .semibold))
                } icon: {
                    Circle()
                        .fill(state.color)
                        .frame(width: 6, height: 6)
                }
                .foregroundStyle(.white.opacity(0.94))
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(.black.opacity(0.28), in: Capsule())
            }
            Spacer(minLength: 0)
            state.icon
                .resizable()
                .scaledToFit()
                .frame(width: 51, height: 35)
                .foregroundStyle(state.color)
                .frame(width: 76, height: 76)
                .background(.black.opacity(0.23), in: RoundedRectangle(cornerRadius: 20))
                .overlay {
                    RoundedRectangle(cornerRadius: 20)
                        .strokeBorder(.white.opacity(0.12), lineWidth: 1)
                }
                .accessibilityHidden(true)
        }
        .padding(20)
        .background {
            let shape = RoundedRectangle(cornerRadius: 22)
            shape.fill(
                LinearGradient(
                    colors: [Color(red: 0.21, green: 0.30, blue: 0.66),
                             Color(red: 0.10, green: 0.13, blue: 0.25)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(alignment: .trailing) {
                Circle()
                    .strokeBorder(.white.opacity(0.08), lineWidth: 1)
                    .frame(width: 200)
                    .offset(x: 55, y: 36)
                    .accessibilityHidden(true)
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(0.10), lineWidth: 1) }
        }
        .accessibilityElement(children: .combine)
    }
}
