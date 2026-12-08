import CoreGraphics
import Foundation

final class GyroMouse {
    private let sendMouse: (Int, Int, Bool) -> Bool
    var horizontalSensitivity = 1.0
    var verticalSensitivity = 1.0
    var lookMultiplier = 1.0
    var filterStrength = 1.0

    init(sendMouse: @escaping (Int, Int, Bool) -> Bool) {
        self.sendMouse = sendMouse
    }

    private let motionGain = 28.0
    private let horizontalMultiplier = 2.0
    private let maximumReportInterval = 0.004
    // The virtual HID report accepts a symmetric signed-byte range.
    private let maximumEventDelta = Int(Int8.max)

    private var yawGuard = AxisSpikeGuard()
    private var pitchGuard = AxisSpikeGuard()
    private var largestMouseDelta = 0
    private var shortenedIntervals = 0
    private var limitedMouseEvents = 0
    private var last: TimeInterval?
    private var lastReport: TimeInterval?
    private var leftButtonDown = false
    private var buttonEvents = 0
    private var remainder = CGPoint.zero
    private(set) var posted = 0
    private var timingGaps = 0
    private var longestInterval: TimeInterval = 0

    func printDiagnostics() {
        print("Mouse events posted: \(posted)")
        print("Unconfirmed gyro spikes rejected: yaw=\(yawGuard.rejected), pitch=\(pitchGuard.rejected)")
        print("Suspected zero-crossing corrections: yaw=\(yawGuard.zeroCrossingCorrections), pitch=\(pitchGuard.zeroCrossingCorrections)")
        print("Largest posted mouse delta on either axis: \(largestMouseDelta)")
        print("Late reports limited: \(shortenedIntervals), oversized mouse events limited: \(limitedMouseEvents)")
        print("M1 left-button events posted: \(buttonEvents)")
        print("Input timing resets (>60 ms): \(timingGaps)")
        print(String(format: "Longest active report interval: %.1f ms", longestInterval * 1000))
    }

    func setLeftButton(_ pressed: Bool) {
        guard pressed != leftButtonDown, sendMouse(0, 0, pressed) else { return }
        leftButtonDown = pressed
        buttonEvents += 1
    }

    func releaseIfIdle(now: TimeInterval) {
        if let lastReport, now - lastReport >= 0.25 {
            setLeftButton(false)
        }
    }

    func update(_ report: DirewolfReport, now: TimeInterval) {
        lastReport = now
        setLeftButton(report.m1Pressed)
        guard report.leftTriggerPressed || report.m2Pressed else {
            last = nil
            yawGuard.reset()
            pitchGuard.reset()
            remainder = .zero
            return
        }
        let elapsed = last.map { now - $0 } ?? 0
        last = now
        longestInterval = max(longestInterval, elapsed)
        if elapsed > 0.06 {
            timingGaps += 1
            yawGuard.reset()
            pitchGuard.reset()
            remainder = .zero
        }
        let yaw = report.yaw
        let pitch = report.pitch
        let guardedYaw = yawGuard.update(yaw)
        let guardedPitch = pitchGuard.update(pitch)
        guard elapsed > 0, elapsed <= 0.06 else { return }

        // A late callback should not apply the newest angular rate to an entire stall.
        let dt = min(elapsed, maximumReportInterval)
        if elapsed > maximumReportInterval { shortenedIntervals += 1 }
        let multiplier = report.leftTriggerPressed ? 1.0 : lookMultiplier
        let horizontalScale = motionGain * horizontalSensitivity * dt * multiplier
        let verticalScale = motionGain * verticalSensitivity * dt * multiplier
        let filteredYaw = Double(yaw) + Double(guardedYaw - yaw) * filterStrength
        let filteredPitch = Double(pitch) + Double(guardedPitch - pitch) * filterStrength
        remainder.x += filteredYaw * horizontalScale * horizontalMultiplier
        remainder.y += filteredPitch * verticalScale
        let requestedX = Int(remainder.x)
        let requestedY = Int(remainder.y)
        let dx = min(max(requestedX, -maximumEventDelta), maximumEventDelta)
        let dy = min(max(requestedY, -maximumEventDelta), maximumEventDelta)
        guard dx != 0 || dy != 0,
              sendMouse(dx, dy, leftButtonDown) else { return }
        if dx != requestedX || dy != requestedY { limitedMouseEvents += 1 }
        // Drop excess motion rather than delivering it later as a second jump.
        remainder.x -= CGFloat(requestedX)
        remainder.y -= CGFloat(requestedY)
        largestMouseDelta = max(largestMouseDelta, max(abs(dx), abs(dy)))
        posted += 1
    }
}

