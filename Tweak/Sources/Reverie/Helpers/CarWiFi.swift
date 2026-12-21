import UIKit

/// Handles the "unlock → radios on → join the car network" part of the flow.
///
/// Wi-Fi and Bluetooth are powered on first, then the driver-configured SSID is
/// joined. CarPlay itself is then left to iOS: once the phone is on the car's
/// network and Bluetooth is up, the head unit re-establishes the session.
enum CarWiFi {
    private static var lastAttempt: Date = .distantPast

    /// Called on a locked → unlocked transition. Throttled so repeated unlock
    /// polls in a short window do not fire several join attempts.
    static func onUnlock() {
        let now: Date = .init()
        guard now.timeIntervalSince(lastAttempt) > 5 else {
            return
        }
        lastAttempt = now

        Log.info("unlock detected: ensuring radios on")
        Radios.ensureOn()

        guard !Preferences.wifiSSID.isEmpty else {
            Log.info("wifi join: no SSID configured, skipped")
            return
        }

        if CarPlay.isActive {
            Log.info("wifi join: CarPlay already active, skipped")
            return
        }

        let ssid: String = Preferences.wifiSSID
        let password: String = Preferences.wifiPassword
        WiFi.join(ssid: ssid, password: password)

        // Sample the associated SSID shortly after so the log shows whether
        // the join actually landed. WiFi join is asynchronous.
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) {
            let associated: String = WiFi.currentSSID ?? "<none>"
            Log.info("wifi associated SSID = \(associated), target = \(ssid)")
        }
    }
}
