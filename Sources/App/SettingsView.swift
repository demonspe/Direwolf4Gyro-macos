import SwiftUI

struct SettingsView: View {
    @ObservedObject var session: GyroSession

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ControllerStatusView(state: session.controllerState)
            controls
            HStack(spacing: 18) {
                shortcut("LT", action: "Hold to aim")
                shortcut("M2", action: "Hold to look")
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
            percentageSlider("Horizontal Sensitivity", value: $session.horizontalSensitivity, range: 25...300)
            percentageSlider("Vertical Sensitivity", value: $session.verticalSensitivity, range: 25...300)
            HStack {
                Text("25%")
                Spacer()
                Button("Reset both to 100%") {
                    session.horizontalSensitivity = 100
                    session.verticalSensitivity = 100
                }
                .buttonStyle(.link)
                .disabled(session.horizontalSensitivity == 100 && session.verticalSensitivity == 100)
                Spacer()
                Text("300%")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Divider()
            percentageSlider("Look Multiplier", value: $session.lookMultiplier, range: 25...300)
                .help("Scales sensitivity on both axes while holding M2.")
            Divider()
            percentageSlider("Spike Filter", value: $session.filterStrength, range: 0...100)
                .help("Controls how strongly sudden gyro jumps are corrected.")
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 18)
                .fill(.quaternary.opacity(0.24))
                .strokeBorder(.primary.opacity(0.08), lineWidth: 1)
        }
    }

    private func percentageSlider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text("\(Int(value.wrappedValue))%")
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .frame(minWidth: 52)
                    .padding(.vertical, 5)
                    .background(.quaternary.opacity(0.45), in: Capsule())
            }
            Slider(value: value, in: range, step: 5)
                .accessibilityLabel(title)
                .accessibilityValue("\(Int(value.wrappedValue))%")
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
