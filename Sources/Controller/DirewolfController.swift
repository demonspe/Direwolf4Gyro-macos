import Foundation
import IOKit.hid

enum DirewolfController {
    static let productName = "Flydigi Direwolf 4"

    static let xInputMatching: [String: Any] = [
        kIOHIDVendorIDKey: 0x045e,
        kIOHIDProductIDKey: 0x028e,
        kIOHIDTransportKey: "USB",
        kIOHIDProductKey: productName,
    ]

    // Use USB discovery so the menu icon also works when HID reading is off.
    static func isConnectedOverUSB() -> Bool? {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("IOUSBHostDevice"),
              IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            let product = IORegistryEntryCreateCFProperty(service, "USB Product Name" as CFString,
                                                          kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            if product == productName { return true }
        }
        return false
    }
}
