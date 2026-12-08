import Combine
import Darwin
import Foundation
import IOKit.hid
import OSLog

final class GyroSession: ObservableObject {
    private static let logger = Logger(subsystem: "local.direwolf.gyro", category: "VirtualMouse")

    @Published private(set) var enabled = false
    @Published private(set) var controllerConnected = false
    @Published private(set) var mouseReady = false
    @Published private(set) var stopping = false
    @Published private(set) var status = ""
    @Published var horizontalSensitivity: Double {
        didSet {
            UserDefaults.standard.set(horizontalSensitivity, forKey: "gyroHorizontalSensitivity")
            mouse?.horizontalSensitivity = horizontalSensitivity / 100
        }
    }
    @Published var verticalSensitivity: Double {
        didSet {
            UserDefaults.standard.set(verticalSensitivity, forKey: "gyroVerticalSensitivity")
            mouse?.verticalSensitivity = verticalSensitivity / 100
        }
    }
    @Published var lookMultiplier: Double {
        didSet {
            UserDefaults.standard.set(lookMultiplier, forKey: "gyroLookMultiplier")
            mouse?.lookMultiplier = lookMultiplier / 100
        }
    }
    @Published var filterStrength: Double {
        didSet {
            UserDefaults.standard.set(filterStrength, forKey: "gyroFilterStrength")
            mouse?.filterStrength = filterStrength / 100
        }
    }

    private var folder: URL?
    private var listener: Int32 = -1
    private var connection: Int32 = -1
    private var helper: Process?
    private var timer: Timer?
    private var connectionMonitor: Timer?
    private var manager: IOHIDManager?
    private var mouse: GyroMouse?
    private var outputFailed = false

    init() {
        let previousSensitivity = Self.savedSensitivity("gyroSensitivity", fallback: 100)
        horizontalSensitivity = Self.savedSensitivity("gyroHorizontalSensitivity", fallback: previousSensitivity)
        verticalSensitivity = Self.savedSensitivity("gyroVerticalSensitivity", fallback: previousSensitivity)
        lookMultiplier = Self.savedSensitivity("gyroLookMultiplier", fallback: 100)
        let savedFilter = UserDefaults.standard.object(forKey: "gyroFilterStrength") as? Double ?? 100
        filterStrength = savedFilter.isFinite ? min(max(savedFilter, 0), 100) : 100
        refreshControllerConnection()
        let monitor = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.refreshControllerConnection()
        }
        RunLoop.main.add(monitor, forMode: .common)
        connectionMonitor = monitor
    }

    deinit { connectionMonitor?.invalidate() }

    private static func savedSensitivity(_ key: String, fallback: Double) -> Double {
        let saved = UserDefaults.standard.object(forKey: key) as? Double ?? fallback
        return saved.isFinite ? min(max(saved, 25), 300) : fallback
    }

    private func refreshControllerConnection() {
        guard let connected = DirewolfController.isConnectedOverUSB() else { return }
        if controllerConnected != connected { controllerConnected = connected }
    }

    var controllerState: ControllerState {
        if !controllerConnected { return .disconnected }
        return mouseReady ? .active : .connected
    }

    func setEnabled(_ value: Bool) {
        guard value != enabled, !stopping else { return }
        if !value {
            stop()
            return
        }
        do {
            try start()
        } catch {
            stop(status: error.localizedDescription)
        }
    }

    private func start() throws {
        let daemon = "/Library/Application Support/org.pqrs/Karabiner-DriverKit-VirtualHIDDevice/Applications/Karabiner-VirtualHIDDevice-Daemon.app/Contents/MacOS/Karabiner-VirtualHIDDevice-Daemon"
        guard FileManager.default.isExecutableFile(atPath: daemon),
              let bridge = Bundle.main.url(forAuxiliaryExecutable: "direwolf-hid-bridge") else {
            throw SessionError("The Karabiner driver or app helper is missing.")
        }
        guard let folderPath = strdup("/private/tmp/direwolf.XXXXXX") else { throw posixError() }
        defer { free(folderPath) }
        guard mkdtemp(folderPath) != nil else { throw posixError() }
        let workingFolder = URL(fileURLWithPath: String(cString: folderPath), isDirectory: true)
        folder = workingFolder
        let path = workingFolder.appendingPathComponent("mouse.sock").path
        try openListener(path: path)

        // The helper owns only the virtual mouse. HID input and preferences stay unprivileged.
        let quote: (String) -> String = { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let script = """
        daemon_pid=
        cleanup() {
          if [ -n "$daemon_pid" ]; then
            kill "$daemon_pid" 2>/dev/null
            wait "$daemon_pid" 2>/dev/null
          fi
        }
        service_ready() {
          \(quote(bridge.path)) --check-service
        }
        trap cleanup EXIT
        if ! service_ready; then
          \(quote(daemon)) </dev/null >/dev/null 2>&1 &
          daemon_pid=$!
          i=0
          until service_ready; do
            if [ "$i" -ge 50 ] || ! kill -0 "$daemon_pid" 2>/dev/null; then
              printf '%s\\n' 'The Karabiner service did not start.' >&2
              exit 1
            fi
            sleep 0.1
            i=$((i+1))
          done
        fi
        \(quote(bridge.path)) --socket \(quote(path))
        """
        let child = Process()
        let diagnostics = Pipe()
        child.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        child.arguments = ["-e", "on run argv", "-e", "do shell script (item 1 of argv) with administrator privileges",
                           "-e", "end run", script]
        child.standardOutput = FileHandle.nullDevice
        child.standardError = diagnostics
        child.terminationHandler = { [weak self] process in
            let message = String(data: diagnostics.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            DispatchQueue.main.async {
                guard let self, self.helper === process else { return }
                self.helper = nil
                self.stopping = false
                guard self.enabled else { return }
                if message.contains("(-128)") {
                    self.stop(status: "Activation canceled")
                    return
                }
                Self.logger.error("Virtual mouse helper exited (\(process.terminationStatus)): \(message)")
                let startupError = "The Karabiner service did not start."
                self.stop(status: message.contains(startupError) ? startupError : "The virtual mouse helper stopped.")
            }
        }
        try child.run()
        helper = child
        enabled = true
        status = "Starting the virtual mouse…"
        let tick = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(tick, forMode: .common)
        timer = tick
    }

    private func openListener(path: String) throws {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = Array(path.utf8CString)
        guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else {
            throw SessionError("The socket path is too long.")
        }
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes.map { UInt8(bitPattern: $0) }) }
        listener = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listener >= 0, fcntl(listener, F_SETFL, O_NONBLOCK) == 0 else { throw posixError() }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(listener, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0, listen(listener, 2) == 0 else { throw posixError() }
    }

    private func poll() {
        if outputFailed {
            stop(status: "Connection to the virtual mouse was lost.")
            return
        }
        if connection < 0 {
            let peer = accept(listener, nil, nil)
            guard peer >= 0 else {
                if errno != EAGAIN && errno != EWOULDBLOCK && errno != EINTR {
                    stop(status: "Could not connect to the virtual mouse.")
                }
                return
            }
            var uid: uid_t = 1
            var gid: gid_t = 0
            var noSignal: Int32 = 1
            guard getpeereid(peer, &uid, &gid) == 0, uid == 0,
                  fcntl(peer, F_SETFL, O_NONBLOCK) == 0,
                  setsockopt(peer, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size)) == 0 else {
                close(peer)
                return
            }
            connection = peer
            startHID()
        }
        if let manager {
            let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
            let connected = !devices.isEmpty
            if mouseReady != connected { mouseReady = connected }
            let message = connected ? "" : "Connect your Direwolf 4 via USB in XInput mode."
            if status != message { status = message }
        }
        mouse?.releaseIfIdle(now: ProcessInfo.processInfo.systemUptime)
    }

    private func startHID() {
        let input = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(input, DirewolfController.xInputMatching as CFDictionary)
        IOHIDManagerRegisterInputReportCallback(input, { context, result, _, _, id, report, length in
            guard result == kIOReturnSuccess, id == 0, let context, length == 20 || length == 32 else { return }
            let session = Unmanaged<GyroSession>.fromOpaque(context).takeUnretainedValue()
            let bytes = Array(UnsafeBufferPointer(start: report, count: length))
            guard let report = DirewolfReport(bytes) else { return }
            session.mouse?.update(report, now: ProcessInfo.processInfo.systemUptime)
        }, Unmanaged.passUnretained(self).toOpaque())
        let loop = CFRunLoopGetMain()!
        IOHIDManagerScheduleWithRunLoop(input, loop, CFRunLoopMode.commonModes.rawValue)
        guard IOHIDManagerOpen(input, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
            IOHIDManagerUnscheduleFromRunLoop(input, loop, CFRunLoopMode.commonModes.rawValue)
            stop(status: "Allow Direwolf 4 Gyro Mouse in System Settings → Privacy & Security → Input Monitoring, then relaunch the app.")
            return
        }
        manager = input
        mouse = GyroMouse { [weak self] x, y, pressed in
            guard let self, self.connection >= 0 else { return false }
            let bytes = [UInt8(truncatingIfNeeded: x), UInt8(truncatingIfNeeded: y), pressed ? 1 : 0]
            let sent = bytes.withUnsafeBytes { write(self.connection, $0.baseAddress, $0.count) }
            if sent != bytes.count { self.outputFailed = true }
            return sent == bytes.count
        }
        mouse?.horizontalSensitivity = horizontalSensitivity / 100
        mouse?.verticalSensitivity = verticalSensitivity / 100
        mouse?.lookMultiplier = lookMultiplier / 100
        mouse?.filterStrength = filterStrength / 100
    }

    func stop(status: String = "") {
        timer?.invalidate()
        timer = nil
        mouse?.setLeftButton(false)
        mouse = nil
        mouseReady = false
        if let manager {
            IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain()!, CFRunLoopMode.commonModes.rawValue)
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            self.manager = nil
        }
        if connection >= 0 { close(connection); connection = -1 }
        if listener >= 0 { close(listener); listener = -1 }
        if let folder { try? FileManager.default.removeItem(at: folder); self.folder = nil }
        stopping = helper != nil
        outputFailed = false
        enabled = false
        self.status = status
    }

    private func posixError() -> Error { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
}

struct SessionError: LocalizedError {
    let errorDescription: String?
    init(_ description: String) { errorDescription = description }
}
