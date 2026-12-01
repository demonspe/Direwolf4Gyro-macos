import CoreGraphics
import Foundation

final class GyroMouse {
    private let sendMouse: (Int, Int, Bool) -> Bool
    var sensitivity = 1.0

    init(sendMouse: @escaping (Int, Int, Bool) -> Bool) {
        self.sendMouse = sendMouse
    }

    // Baseline validated in Ready or Not: no dead zone or temporal smoothing.
    private let slowGain = 28.0
    private let fastGain = 14.0
    private let fastTurnThreshold = 120.0
    private let horizontalMultiplier = 2.0
    private let maximumReportInterval = 0.004
    private let maximumEventDelta = 12

    private var horizontalReversal = HorizontalReversalLimit()
    private var limitedReversalEvents = 0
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
    private var fastSamples = 0
    private var timingGaps = 0
    private var longestInterval: TimeInterval = 0

    func printDiagnostics() {
        print("Mouse events posted: \(posted)")
        print("Unconfirmed gyro spikes rejected: yaw=\(yawGuard.rejected), pitch=\(pitchGuard.rejected)")
        print("Suspected zero-crossing corrections: yaw=\(yawGuard.zeroCrossingCorrections), pitch=\(pitchGuard.zeroCrossingCorrections)")
        print("Largest posted mouse delta on either axis: \(largestMouseDelta)")
        print("Late reports limited: \(shortenedIntervals), oversized mouse events limited: \(limitedMouseEvents)")
        print("Horizontal reversal events limited: \(limitedReversalEvents)")
        print("M1 left-button events posted: \(buttonEvents)")
        print("Samples above fast-turn threshold: \(fastSamples)")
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

    func update(yaw: Int, pitch: Int, active: Bool, fire: Bool, now: TimeInterval) {
        lastReport = now
        setLeftButton(fire)
        guard active else {
            last = nil
            horizontalReversal = HorizontalReversalLimit()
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
            horizontalReversal = HorizontalReversalLimit()
            yawGuard.reset()
            pitchGuard.reset()
            remainder = .zero
        }
        let guardedYaw = yawGuard.update(yaw)
        let guardedPitch = pitchGuard.update(pitch)
        guard elapsed > 0, elapsed <= 0.06 else { return }

        func speed(_ value: Int) -> Double {
            let magnitude = Double(abs(value))
            // Preserve slow aim and reduce gain past the knee without flattening fast turns.
            let speed = min(magnitude, fastTurnThreshold) * slowGain + max(magnitude - fastTurnThreshold, 0) * fastGain
            return (value < 0 ? -speed : speed) * sensitivity
        }
        if Double(max(abs(yaw), abs(pitch))) > fastTurnThreshold {
            fastSamples += 1
        }
        // A late callback should not apply the newest angular rate to an entire stall.
        let dt = min(elapsed, maximumReportInterval)
        if elapsed > maximumReportInterval { shortenedIntervals += 1 }
        remainder.x += speed(guardedYaw) * dt * horizontalMultiplier
        remainder.y += speed(guardedPitch) * dt
        let requestedX = Int(remainder.x)
        let requestedY = Int(remainder.y)
        let largestRequested = max(abs(requestedX), abs(requestedY))
        let scale = min(1, Double(maximumEventDelta) / Double(max(1, largestRequested)))
        let scaledX = Int((Double(requestedX) * scale).rounded())
        let dx = horizontalReversal.apply(to: scaledX, yaw: guardedYaw, now: now)
        let dy = Int((Double(requestedY) * scale).rounded())
        guard dx != 0 || dy != 0,
              sendMouse(dx, dy, leftButtonDown) else { return }
        if largestRequested > maximumEventDelta { limitedMouseEvents += 1 }
        if dx != scaledX { limitedReversalEvents += 1 }
        // Drop excess motion rather than delivering it later as a second jump.
        remainder.x -= CGFloat(requestedX)
        remainder.y -= CGFloat(requestedY)
        largestMouseDelta = max(largestMouseDelta, max(abs(dx), abs(dy)))
        posted += 1
    }
}

