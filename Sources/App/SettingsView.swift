import SwiftUI

struct SettingsView: View {
    @ObservedObject var session: GyroSession

    private var sensitivity: Binding<Double> {
        Binding(
            get: { session.sensitivity },
            set: { value in
                let stepped = (value / 5).rounded() * 5
                if session.sensitivity != stepped { session.sensitivity = stepped }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ControllerStatusView(state: session.controllerState)
            controls
            HStack(spacing: 18) {
                shortcut("M2", action: "Hold to aim")
                shortcut("M1", action: "Left click")
            }
            .padding(.horizontal, 4)
        }
        .padding(20)
        .frame(width: 420)
        .background(.background)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 13) {
            Toggle("Gyro to Mouse", isOn: Binding(get: { session.enabled }, set: session.setEnabled))
                .toggleStyle(.switch)
                .disabled(session.stopping)
                .font(.system(size: 14, weight: .semibold))
            if !session.status.isEmpty && session.status != session.controllerState.title {
                Text(session.status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            HStack {
                Text("Sensitivity")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text("\(Int(session.sensitivity))%")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .frame(minWidth: 52)
                    .padding(.vertical, 5)
                    .background(.quaternary.opacity(0.45), in: Capsule())
            }
            Slider(value: sensitivity, in: 25...300)
                .accessibilityLabel("Sensitivity")
                .accessibilityValue("\(Int(session.sensitivity))%")
            HStack {
                Text("25%")
                Spacer()
                Button("Reset to 100%") { session.sensitivity = 100 }
                    .buttonStyle(.link)
                    .disabled(session.sensitivity == 100)
                Spacer()
                Text("300%")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 18)
                .fill(.quaternary.opacity(0.24))
                .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
        }
    }

    private func shortcut(_ key: String, action: String) -> some View {
        HStack(spacing: 6) {
            Text(key)
                .font(.system(.caption, design: .monospaced, weight: .semibold))
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(.quaternary.opacity(0.55), in: RoundedRectangle(cornerRadius: 5))
            Text(action)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
