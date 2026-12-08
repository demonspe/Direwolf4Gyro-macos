import Foundation

struct AxisSpikeGuard {
    private let jumpThreshold = 128
    private let zeroCrossingWindow = 32
    private var accepted: Int?
    private var pending: Int?
    private var confirmations = 0
    private(set) var rejected = 0
    private(set) var zeroCrossingCorrections = 0

    mutating func reset() {
        rejected += confirmations
        accepted = nil
        pending = nil
        confirmations = 0
    }

    mutating func update(_ sample: Int) -> Int {
        guard let previous = accepted else {
            accepted = sample
            return sample
        }
        if abs(sample - previous) < jumpThreshold {
            rejected += confirmations
            pending = nil
            confirmations = 0
            accepted = sample
            return sample
        }

        // A stale high nibble near a sign change produces a step of 256.
        let lowByte = Int(Int8(truncatingIfNeeded: sample))
        let looksLikeZeroCrossing = abs(previous) <= zeroCrossingWindow
            && abs(lowByte) <= zeroCrossingWindow && abs(sample - lowByte) == 256
        if let candidate = pending, abs(sample - candidate) < jumpThreshold {
            confirmations += 1
        } else {
            rejected += confirmations
            confirmations = 1
        }
        pending = sample
        if confirmations >= (looksLikeZeroCrossing ? 3 : 2) {
            pending = nil
            confirmations = 0
            accepted = sample
            return sample
        }
        if looksLikeZeroCrossing {
            zeroCrossingCorrections += 1
            return lowByte
        }
        return previous
    }
}
