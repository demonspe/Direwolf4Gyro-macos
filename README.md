# Direwolf 4 Gyro Mouse

Direwolf 4 Gyro Mouse turns the Flydigi Direwolf 4 gyroscope into mouse input on macOS. It reads the controller over USB in XInput mode and sends relative mouse reports through Karabiner's virtual HID mouse. Standard gamepad input remains available to the game.

- Hold **LT** (left trigger) to aim with the gyro.
- Hold **M2** to look around with the gyro. **Look Multiplier** scales both axes for M2 and defaults to **100%**, the same sensitivity as LT. Holding both uses LT sensitivity.
- Hold **M1** for the left mouse button.
- Adjust horizontal and vertical sensitivity independently. At **100%** on both sliders, horizontal sensitivity is twice the vertical sensitivity.
- Adjust **Spike Filter** from **0%** to turn off spike correction to **100%** for full correction.
- Use the menu bar icon to see whether the controller is disconnected, connected, or ready for gyro aiming.

## Build from source

You'll need macOS, the Xcode Command Line Tools with a C++23-capable compiler, and the source archive for [Karabiner VirtualHIDDevice 8.9.0](https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice/releases/tag/v8.9.0). Extract the archive and pass its directory to the build script:

```sh
./scripts/build.sh /path/to/Karabiner-DriverKit-VirtualHIDDevice-8.9.0
open "build/Direwolf 4 Gyro Mouse.app"
```

The script builds for the host architecture with a macOS 14.0 deployment target. Development and hardware testing have been on Apple Silicon. The app is ad hoc signed for local development. A distributed build needs Developer ID signing and notarization.

## Run

1. Install and activate [Karabiner VirtualHIDDevice 8.9.0](third-party/karabiner/README.md) using the signed installer preserved in this repository. Follow the [driver activation instructions](https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice#usage) and approve the extension in macOS.
2. Connect the Direwolf 4 by USB cable or its 2.4 GHz USB receiver and switch it to **XInput**.
3. Open Direwolf 4 Gyro Mouse and enable gyro-to-mouse. Approve the macOS administrator prompt for the virtual mouse helper.
4. If the app reports that it cannot read the controller, enable **Direwolf 4 Gyro Mouse** in **System Settings → Privacy & Security → Input Monitoring**, then relaunch it.

The app reads the controller as the current user. Its privileged helper sends mouse reports to Karabiner over a local connection. The app starts the Karabiner daemon when needed.

## Source layout

| Path | Responsibility |
| --- | --- |
| `Sources/App` | SwiftUI window, menu bar status, and input session lifecycle |
| `Sources/Controller` | USB discovery, HID matching, and Direwolf report decoding |
| `Sources/Gyro` | Motion processing, sensitivity, and mouse button state |
| `Sources/KarabinerBridge` | Virtual HID mouse client and standalone mouse diagnostics |
| `Sources/Probe` | Terminal tool for inspecting controller reports and testing mouse output |
| `Resources` | macOS app bundle metadata |
| `scripts/build.sh` | Builds the app and diagnostic probe |

Run `./build/direwolf-probe 24` to inspect the raw report stream and test yaw and pitch. Build output and third-party dependencies live outside the source tree tracked by Git.

## References

- [Flydigi-Linux v0.2.0](https://github.com/AksharLeo/Flydigi-Linux/releases/tag/v0.2.0) documents the Direwolf 4 XInput report format used by the Swift decoder.
- [Karabiner VirtualHIDDevice](https://github.com/pqrs-org/Karabiner-DriverKit-VirtualHIDDevice) supplies the virtual pointing device and the C++ client API.
