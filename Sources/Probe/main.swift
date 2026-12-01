import CoreGraphics
import Darwin
import Dispatch
import Foundation
import GameController
import IOKit.hid

let outputMode = CommandLine.arguments.dropFirst().first
let hidMouseMode = outputMode == "--hid-mouse"
let mouseMode = hidMouseMode || outputMode == "--mouse"
let args = CommandLine.arguments.dropFirst(mouseMode ? 2 : 1)
let phases = [
    "REST: keep the controller still without touching controls",
    "YAW: rotate left and right without touching controls",
    "PITCH: tilt forward and back without touching controls",
    "BUTTON: keep it still and press a face button repeatedly",
]
guard args.count <= 1, let duration = Double(args.first ?? "24"),
      duration.isFinite, (8...120).contains(duration) else {
    fputs("Usage: direwolf-probe [--mouse | --hid-mouse] [seconds, 8–120]\n", stderr)
    exit(2)
}
// In HID mode stdout carries three-byte mouse reports. Keep logs on stderr.
let hidOutput: Int32
if hidMouseMode {
    hidOutput = dup(STDOUT_FILENO)
    guard hidOutput >= 0, dup2(STDERR_FILENO, STDOUT_FILENO) >= 0 else {
        perror("Could not set up HID output")
        exit(1)
    }
    signal(SIGPIPE, SIG_IGN)
} else {
    hidOutput = -1
}
setlinebuf(stdout)

if mouseMode && !hidMouseMode && !CGPreflightPostEventAccess() && !CGRequestPostEventAccess() {
    fputs("Allow this Terminal to control your Mac in Privacy & Security > Accessibility, then run again.\n", stderr)
    exit(1)
}

func sendProbeMouse(dx: Int, dy: Int, pressed: Bool) -> Bool {
    if hidMouseMode {
        let report = [UInt8(truncatingIfNeeded: dx), UInt8(truncatingIfNeeded: dy), pressed ? 1 : 0]
        let written = report.withUnsafeBytes { write(hidOutput, $0.baseAddress, $0.count) }
        guard written == report.count else {
            fputs("Virtual HID mouse pipe closed.\n", stderr)
            exit(1)
        }
        return true
    }

    let type: CGEventType
    if dx == 0 && dy == 0 {
        type = pressed ? .leftMouseDown : .leftMouseUp
    } else {
        type = pressed ? .leftMouseDragged : .mouseMoved
    }
    guard let current = CGEvent(source: nil)?.location,
          let event = CGEvent(mouseEventSource: nil, mouseType: type,
                              mouseCursorPosition: CGPoint(x: current.x + CGFloat(dx), y: current.y + CGFloat(dy)),
                              mouseButton: .left) else { return false }
    event.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx))
    event.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy))
    event.post(tap: .cghidEventTap)
    return true
}

final class Probe {
    let mouse = mouseMode ? GyroMouse(sendMouse: sendProbeMouse) : nil
    var reports = 0
    var phase = 0
    var axisRanges: [Int: [String: ClosedRange<Int>]] = [:]
    var previous: [String: [UInt8]] = [:]
    var changedOffsets: [String: Set<Int>] = [:]

    func report(id: UInt32, bytes: [UInt8]) {
        reports += 1
        let key = "id=\(id) length=\(bytes.count)"
        if let prior = previous[key] {
            for index in bytes.indices where bytes[index] != prior[index] {
                changedOffsets[key, default: []].insert(index)
            }
        } else {
            print("First HID report \(key): \(hex(bytes))")
        }
        previous[key] = bytes
        guard id == 0, let report = DirewolfReport(bytes) else { return }
        if let mouse {
            mouse.update(yaw: report.yaw, pitch: report.pitch, active: report.m2Pressed,
                         fire: report.m1Pressed,
                         now: ProcessInfo.processInfo.systemUptime)
            return
        }
        for (axis, value) in [("yaw", report.yaw), ("pitch", report.pitch)] {
            let range = axisRanges[phase]?[axis] ?? value...value
            axisRanges[phase, default: [:]][axis] =
                min(range.lowerBound, value)...max(range.upperBound, value)
        }
    }

    func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined(separator: " ")
    }

    func summary() {
        print("HID reports received: \(reports)")
        if let mouse {
            mouse.printDiagnostics()
            return
        }
        for (index, phaseName) in phases.enumerated() {
            let ranges = ["yaw", "pitch"].map { axis in
                guard let range = axisRanges[index]?[axis] else { return "\(axis): no data" }
                return "\(axis): \(range.lowerBound)...\(range.upperBound)"
            }.joined(separator: " | ")
            print("\(phaseName): \(ranges)")
        }
        for key in previous.keys.sorted() {
            print("\(key): changed offsets \(changedOffsets[key, default: []].sorted()); last: \(hex(previous[key, default: []]))")
        }
    }
}

let probe = Probe()
let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, DirewolfController.xInputMatching as CFDictionary)
IOHIDManagerRegisterInputReportCallback(manager, { context, result, _, _, id, data, length in
    guard result == kIOReturnSuccess, let context, length > 0 else { return }
    Unmanaged<Probe>.fromOpaque(context).takeUnretainedValue()
        .report(id: id, bytes: Array(UnsafeBufferPointer(start: data, count: length)))
}, Unmanaged.passUnretained(probe).toOpaque())
guard let loop = CFRunLoopGetCurrent() else { exit(1) }
IOHIDManagerScheduleWithRunLoop(manager, loop, CFRunLoopMode.defaultMode.rawValue)
let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
print(String(format: "Non-exclusive IOHIDManagerOpen: 0x%08x", UInt32(bitPattern: openResult)))
if openResult == kIOReturnNotPermitted {
    print("macOS denied HID access in this process. Try from a local Terminal session.")
}
let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
for device in devices {
    let name = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) ?? "?" as CFString
    let usage = IOHIDDeviceGetProperty(device, kIOHIDPrimaryUsageKey as CFString) ?? "?" as CFString
    print("USB device: \(name), HID usage: \(usage)")
}
print("Matched USB HID devices: \(devices.count)")
var interrupted = false
let interruptSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
signal(SIGINT, SIG_IGN)
interruptSource.setEventHandler { interrupted = true }
interruptSource.resume()
if mouseMode {
    print("Hold M2 for gyro aim. M1 holds the left mouse button. Ctrl+C quits.")
}
let started = Date()
let deadline = started.addingTimeInterval(duration)
let phaseDuration = duration / Double(phases.count)
var announcedPhase = -1
var announced: Set<ObjectIdentifier> = []
var lastMotion = Date.distantPast
while !interrupted && Date() < deadline {
    let now = Date()
    probe.mouse?.releaseIfIdle(now: ProcessInfo.processInfo.systemUptime)
    let phase = min(phases.count - 1, max(0, Int(now.timeIntervalSince(started) / phaseDuration)))
    if !mouseMode && phase != announcedPhase {
        probe.phase = phase
        announcedPhase = phase
        print("\(phases[phase]) (\(Int(phaseDuration)) s)")
    }
    for controller in GCController.controllers() {
        let name = controller.vendorName ?? "Unknown"
        if announced.insert(ObjectIdentifier(controller)).inserted {
            print("GameController: \(name), motion: \(controller.motion == nil ? "unavailable" : "available")")
        }
        if let motion = controller.motion, now.timeIntervalSince(lastMotion) >= 0.25 {
            let rate = motion.rotationRate
            print(String(format: "%@: rotation rate x=%.4f y=%.4f z=%.4f rad/s", name, rate.x, rate.y, rate.z))
            lastMotion = now
        }
    }
    RunLoop.current.run(until: min(deadline, now.addingTimeInterval(0.05)))
}
probe.mouse?.setLeftButton(false)
if hidMouseMode { close(hidOutput) }
interruptSource.cancel()
if announced.isEmpty { print("GameController: no controllers visible") }
probe.summary()
IOHIDManagerUnscheduleFromRunLoop(manager, loop, CFRunLoopMode.defaultMode.rawValue)
if openResult == kIOReturnSuccess {
    IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
}
