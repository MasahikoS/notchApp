import Foundation
import IOKit.ps
import Observation

public struct SystemBatteryInfo: Equatable, Sendable {
    public let hasBattery: Bool
    public let percentage: Int?
    public let isCharging: Bool
    public let isPluggedIn: Bool
    public let timeRemainingMinutes: Int?

    public init(
        hasBattery: Bool,
        percentage: Int? = nil,
        isCharging: Bool = false,
        isPluggedIn: Bool = true,
        timeRemainingMinutes: Int? = nil
    ) {
        self.hasBattery = hasBattery
        self.percentage = percentage
        self.isCharging = isCharging
        self.isPluggedIn = isPluggedIn
        self.timeRemainingMinutes = timeRemainingMinutes
    }

    public var statusDescription: String {
        guard hasBattery, let pct = percentage else {
            return "AC 電源（バッテリー非搭載）"
        }
        if isCharging {
            return "充電中 \(pct)%"
        } else if isPluggedIn {
            return "電源接続 \(pct)%"
        } else if let mins = timeRemainingMinutes, mins > 0 {
            let h = mins / 60
            let m = mins % 60
            return h > 0 ? "\(pct)%（残り約 \(h)時間\(m)分）" : "\(pct)%（残り約 \(m)分）"
        } else {
            return "バッテリー動作 \(pct)%"
        }
    }

    public var systemImage: String {
        guard hasBattery, let pct = percentage else { return "powerplug.fill" }
        if isCharging { return "battery.100percent.bolt" }
        switch pct {
        case 85...100: return "battery.100percent"
        case 60..<85: return "battery.75percent"
        case 35..<60: return "battery.50percent"
        case 15..<35: return "battery.25percent"
        default: return "battery.0percent"
        }
    }
}

/// Reads battery percentage & charging status via public IOKit Power Sources API (Spec §2.11).
public enum SystemPowerService {
    nonisolated public static func currentBatteryInfo() -> SystemBatteryInfo {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef],
              !list.isEmpty else {
            return SystemBatteryInfo(hasBattery: false)
        }

        for ps in list {
            guard let desc = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            let type = desc[kIOPSTypeKey as String] as? String
            if type != kIOPSInternalBatteryType as String && list.count > 1 {
                continue
            }

            let currentCap = desc[kIOPSCurrentCapacityKey as String] as? Int
            let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int
            let pct: Int?
            if let currentCap, let maxCap, maxCap > 0 {
                pct = min(100, max(0, Int((Double(currentCap) / Double(maxCap) * 100.0).rounded())))
            } else {
                pct = currentCap
            }

            let isCharging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
            let powerState = desc[kIOPSPowerSourceStateKey as String] as? String
            let isPluggedIn = (powerState == kIOPSACPowerValue as String)
            let timeToEmpty = desc[kIOPSTimeToEmptyKey as String] as? Int
            let validRemaining = (timeToEmpty ?? -1) > 0 ? timeToEmpty : nil

            return SystemBatteryInfo(
                hasBattery: true,
                percentage: pct,
                isCharging: isCharging,
                isPluggedIn: isPluggedIn,
                timeRemainingMinutes: validRemaining
            )
        }

        return SystemBatteryInfo(hasBattery: false)
    }
}

/// Manages System status (IOKit battery + CoreAudio outputs/volume) refreshed on demand (zero background CPU).
@Observable
@MainActor
public final class SystemStatusStore {
    public var battery: SystemBatteryInfo = SystemBatteryInfo(hasBattery: false)
    public var outputDevices: [AudioOutputDeviceInfo] = []

    public init() {}

    public var currentOutputDevice: AudioOutputDeviceInfo? {
        outputDevices.first(where: \.isDefault) ?? outputDevices.first
    }

    @ObservationIgnored private var isPreviewMode: Bool = false

    public func refresh() {
        guard !isPreviewMode else { return }
        battery = SystemPowerService.currentBatteryInfo()
        outputDevices = SystemAudioService.outputDevices()
    }

    public func selectOutputDevice(_ device: AudioOutputDeviceInfo) {
        if SystemAudioService.setDefaultOutputDevice(device.id) {
            outputDevices = SystemAudioService.outputDevices()
        }
    }

    public func setVolume(_ value: Float) {
        guard let device = currentOutputDevice, device.isVolumeSettable else { return }
        if SystemAudioService.setVolume(value, for: device.id) {
            outputDevices = SystemAudioService.outputDevices()
        }
    }

    public func toggleMute() {
        guard let device = currentOutputDevice else { return }
        if SystemAudioService.setMuted(!device.isMuted, for: device.id) {
            outputDevices = SystemAudioService.outputDevices()
        }
    }

    public func loadPreviewState(battery: SystemBatteryInfo, devices: [AudioOutputDeviceInfo]) {
        self.isPreviewMode = true
        self.battery = battery
        self.outputDevices = devices
    }
}
