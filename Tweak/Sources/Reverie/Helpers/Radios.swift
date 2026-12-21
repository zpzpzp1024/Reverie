import UIKit

/// Best-effort Wi-Fi / Bluetooth power control.
///
/// Sleeping suspends the AP but leaves the radios running, which drains battery
/// on a phone that lives in a parked car. We switch them off on sleep and
/// restore the exact previous state on wake. Wireless CarPlay is given up on
/// purpose: the radios come back at wake and the head unit reconnects then.
///
/// Classes are resolved through the ObjC runtime and every call is a no-op when
/// the class or method is missing, so the tweak still loads on iOS versions
/// where these private APIs drift.
enum Radios {
    private static let statePath: String = "/var/mobile/Library/Logs/Reverie.radios"

    private static var savedWiFi: Bool?
    private static var savedBluetooth: Bool?

    /// Switch off whatever is on and remember it, so restore() can put things
    /// back exactly as they were. Idempotent while already off.
    static func turnOff() {
        guard savedWiFi == nil, savedBluetooth == nil else {
            return
        }

        let wifi: AnyObject? = manager(names: ["WiFiManager", "SBWiFiManager"])
        let bluetooth: AnyObject? = manager(names: ["BluetoothManager", "SBBluetoothController"])

        let wifiWasOn: Bool = wifi.flatMap { isPowered(on: $0) } ?? false
        let bluetoothWasOn: Bool = bluetooth.flatMap { isPowered(on: $0) } ?? false

        savedWiFi = wifiWasOn
        savedBluetooth = bluetoothWasOn
        persist(wifi: wifiWasOn, bluetooth: bluetoothWasOn)

        if wifiWasOn, let wifi = wifi {
            setPowered(false, on: wifi)
        }
        if bluetoothWasOn, let bluetooth = bluetooth {
            setPowered(false, on: bluetooth)
        }

        Log.info("radios off: wifi = \(wifiWasOn), bluetooth = \(bluetoothWasOn)")
    }

    /// Unconditionally power both radios on, used on unlock so the phone is
    /// ready to pick up the car's Wi-Fi and CarPlay. Unlike restore() this does
    /// not depend on a prior sleep: it works even if the device never slept.
    static func ensureOn() {
        clearPersisted()
        savedWiFi = nil
        savedBluetooth = nil

        var wifiNow: Bool = false
        var bluetoothNow: Bool = false

        if let wifi = manager(names: ["WiFiManager", "SBWiFiManager"]) {
            setPowered(true, on: wifi)
            wifiNow = isPowered(on: wifi) ?? true
        }
        if let bluetooth = manager(names: ["BluetoothManager", "SBBluetoothController"]) {
            setPowered(true, on: bluetooth)
            bluetoothNow = isPowered(on: bluetooth) ?? true
        }

        Log.info("radios ensured on: wifi = \(wifiNow), bluetooth = \(bluetoothNow)")
    }

    /// Restore only what we switched off. A user who had Wi-Fi or Bluetooth
    /// disabled before sleeping stays disabled after waking.
    static func restore() {
        let wifiWasOn: Bool
        let bluetoothWasOn: Bool

        if let savedWiFi = savedWiFi, let savedBluetooth = savedBluetooth {
            wifiWasOn = savedWiFi
            bluetoothWasOn = savedBluetooth
        } else if let persisted = readPersisted() {
            // SpringBoard restarted while the device was asleep: the in-memory
            // state is gone but the radios are still off. Recover from disk.
            wifiWasOn = persisted.wifi
            bluetoothWasOn = persisted.bluetooth
        } else {
            return
        }

        self.savedWiFi = nil
        self.savedBluetooth = nil
        clearPersisted()

        if wifiWasOn, let wifi = manager(names: ["WiFiManager", "SBWiFiManager"]) {
            setPowered(true, on: wifi)
        }
        if bluetoothWasOn, let bluetooth = manager(names: ["BluetoothManager", "SBBluetoothController"]) {
            setPowered(true, on: bluetooth)
        }

        Log.info("radios restored: wifi = \(wifiWasOn), bluetooth = \(bluetoothWasOn)")
    }

    // MARK: - Persisted state

    private static func persist(wifi: Bool, bluetooth: Bool) {
        let manager: FileManager = .default
        let directory: String = (statePath as NSString).deletingLastPathComponent
        if !manager.fileExists(atPath: directory) {
            try? manager.createDirectory(atPath: directory, withIntermediateDirectories: true)
        }

        let contents: String = "wifi=\(wifi ? 1 : 0)\nbluetooth=\(bluetooth ? 1 : 0)\n"
        try? contents.write(toFile: statePath, atomically: true, encoding: .utf8)
    }

    private static func readPersisted() -> (wifi: Bool, bluetooth: Bool)? {
        guard let contents: String = try? .init(contentsOfFile: statePath, encoding: .utf8) else {
            return nil
        }

        var wifi: Bool?
        var bluetooth: Bool?
        for line in contents.split(separator: "\n") {
            let pair = line.split(separator: "=", maxSplits: 1)
            guard pair.count == 2 else { continue }
            let value: Bool = pair[1] == "1"
            switch pair[0] {
                case "wifi": wifi = value
                case "bluetooth": bluetooth = value
                default: break
            }
        }

        guard let wifi = wifi, let bluetooth = bluetooth else {
            return nil
        }
        return (wifi, bluetooth)
    }

    private static func clearPersisted() {
        try? FileManager.default.removeItem(atPath: statePath)
    }

    // MARK: - ObjC runtime

    private static func manager(names: [String]) -> AnyObject? {
        for name in names {
            if let instance = SpringBoard.sharedInstance(name) {
                return instance
            }
        }
        return nil
    }

    private static func isPowered(on manager: AnyObject) -> Bool? {
        if let fn: (@convention(c) (AnyObject, Selector) -> Bool) = SpringBoard.implementation("isPowered", on: manager) {
            return fn(manager, sel_registerName("isPowered"))
        }

        // BluetoothManager exposes -state on some iOS versions: 0 is off,
        // anything above is on/connecting/connected.
        if let fn: (@convention(c) (AnyObject, Selector) -> Int32) = SpringBoard.implementation("state", on: manager) {
            return fn(manager, sel_registerName("state")) > 0
        }

        return nil
    }

    private static func setPowered(_ on: Bool, on manager: AnyObject) {
        guard let fn: (@convention(c) (AnyObject, Selector, Bool) -> Void) = SpringBoard.implementation("setPowered:", on: manager) else {
            return
        }
        fn(manager, sel_registerName("setPowered:"), on)
    }
}
