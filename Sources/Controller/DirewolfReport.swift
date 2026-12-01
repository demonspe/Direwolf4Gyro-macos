struct DirewolfReport {
    let yaw: Int
    let pitch: Int
    let m1Pressed: Bool
    let m2Pressed: Bool

    // Wire format reference: Flydigi-Linux v0.2.0, direwolf/gyro.py.
    // The macOS HID callback supplies the first 20 bytes of the 32-byte USB report.
    init?(_ bytes: [UInt8]) {
        guard bytes.count == 20 || bytes.count == 32,
              bytes[0] == 0, bytes[1] == 0x14 else { return nil }
        let high = Int(bytes[16])
        yaw = Self.signed12(Int(bytes[14]) | ((high >> 4) << 8))
        pitch = Self.signed12(Int(bytes[15]) | ((high & 0x0f) << 8))
        m1Pressed = bytes[19] & 0x04 != 0
        m2Pressed = bytes[19] & 0x08 != 0
    }

    private static func signed12(_ value: Int) -> Int {
        value < 2048 ? value : value - 4096
    }
}
