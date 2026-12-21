import UIKit

/// Decides when the device hibernates. Charging is the only automatic wake
/// source and unplugging is the only automatic sleep source, which replaces the
/// old "battery level equals X" rules that could be skipped by the battery
/// notification granularity.
struct Coordinator {
    private static var idleTicks: Int = 0
    private static var wasLocked: Bool = true

    /// Polls are 3s apart, so this is roughly 9s of "unplugged and idle". The
    /// car cuts power and CarPlay at the same time, so this grace period only
    /// needs to cover the head unit finishing its shutdown.
    private static let ticksBeforeSleep: Int = 3
    
    static func start() {
        Reverie.bootstrap()

        // If SpringBoard restarted while the device was asleep, the in-memory
        // state is gone but the radios are still off. Bring them back on a
        // fresh start; this is a no-op when nothing was turned off.
        Radios.restore()
        
        Power.shared.onChargingChanged = { _ in
            tick()
        }
        
        Power.shared.onTick = {
            tick()
        }
        
        Power.shared.start()

        wasLocked = LockScreen.isLocked
        
        Log.info(
            "coordinator started: wakeOnCharge = \(Preferences.wakeOnCharge), "
            + "sleepOnUnplug = \(Preferences.sleepOnUnplug), "
            + "sleepOnlyWhenLocked = \(Preferences.sleepOnlyWhenLocked), "
            + "sleepWithCarPlay = \(Preferences.sleepWithCarPlay)"
        )
    }
    
    static func tick() {
        guard Preferences.isEnabled else {
            return
        }

        trackUnlock()

        // Sample every tick (not just in the sleep path) so CarPlay connect /
        // disconnect transitions are logged regardless of charging state.
        _ = CarPlay.isActive

        if Power.shared.isCharging {
            idleTicks = 0
            
            guard Reverie.isSleeping, Preferences.wakeOnCharge else {
                return
            }
            
            Reverie.wake(reason: .autoWoken)
            return
        }
        
        guard Preferences.sleepOnUnplug, !Reverie.isSleeping else {
            idleTicks = 0
            return
        }
        
        guard canHibernate else {
            idleTicks = 0
            return
        }
        
        idleTicks += 1
        
        guard idleTicks >= ticksBeforeSleep else {
            return
        }
        
        idleTicks = 0
        Reverie.sleep(reason: .autoSlept)
    }
    
    /// Detect a locked → unlocked transition from the poll. Radios come back
    /// on and the configured network is joined so CarPlay can re-establish.
    private static func trackUnlock() {
        let locked: Bool = LockScreen.isLocked
        if wasLocked, !locked {
            CarWiFi.onUnlock()
        }
        wasLocked = locked
    }

    private static var canHibernate: Bool {
        guard Date() >= Reverie.holdUntil else {
            return false
        }
        
        if Preferences.sleepOnlyWhenLocked, !LockScreen.isLocked {
            return false
        }
        
        if !Preferences.sleepWithCarPlay, CarPlay.isActive {
            return false
        }
        
        return true
    }
}
