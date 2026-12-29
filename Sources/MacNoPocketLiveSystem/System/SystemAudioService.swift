import AudioToolbox
import CoreAudio
import Foundation

public struct AudioOutputDeviceInfo: Identifiable, Equatable, Sendable {
    public let id: AudioDeviceID
    public let name: String
    public let transportType: UInt32
    public let isDefault: Bool
    public let volume: Float?
    public let isVolumeSettable: Bool
    public let isMuted: Bool

    public init(
        id: AudioDeviceID,
        name: String,
        transportType: UInt32 = 0,
        isDefault: Bool = false,
        volume: Float? = nil,
        isVolumeSettable: Bool = false,
        isMuted: Bool = false
    ) {
        self.id = id
        self.name = name
        self.transportType = transportType
        self.isDefault = isDefault
        self.volume = volume
        self.isVolumeSettable = isVolumeSettable
        self.isMuted = isMuted
    }

    public var systemImage: String {
        switch transportType {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return "airpodspro"
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort:
            return "display"
        case kAudioDeviceTransportTypeUSB:
            return "headphones"
        case kAudioDeviceTransportTypeAirPlay:
            return "airplayaudio"
        default:
            return "hifispeaker"
        }
    }

    public var isBluetooth: Bool {
        transportType == kAudioDeviceTransportTypeBluetooth || transportType == kAudioDeviceTransportTypeBluetoothLE
    }

    public var nonSettableVolumeReason: String? {
        guard !isVolumeSettable else { return nil }
        switch transportType {
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort:
            return "HDMI / DisplayPort 出力は macOS 公開 API から音量を変更できません（モニター側で調整してください）。"
        default:
            return "この出力デバイスは macOS 公開 API からの音量変更に非対応です。"
        }
    }
}

/// Public CoreAudio wrapper for listing/switching audio output devices and checking volume writability (Spec §2.7 & §2.11).
public enum SystemAudioService {
    nonisolated public static func defaultOutputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        guard status == noErr, deviceID != kAudioObjectUnknown else { return nil }
        return deviceID
    }

    nonisolated public static func outputDevices() -> [AudioOutputDeviceInfo] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize
        ) == noErr, dataSize > 0 else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var ids = Array(repeating: AudioDeviceID(0), count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &dataSize,
            &ids
        ) == noErr else {
            return []
        }

        let defaultID = defaultOutputDeviceID()
        var results: [AudioOutputDeviceInfo] = []
        for id in ids where hasOutputStreams(deviceID: id) {
            let name = deviceName(deviceID: id) ?? "出力デバイス"
            let transport = transportType(deviceID: id)
            let (vol, settable) = volumeInfo(deviceID: id)
            let muted = muteState(deviceID: id)
            results.append(
                AudioOutputDeviceInfo(
                    id: id,
                    name: name,
                    transportType: transport,
                    isDefault: id == defaultID,
                    volume: vol,
                    isVolumeSettable: settable,
                    isMuted: muted
                )
            )
        }
        return results
    }

    @discardableResult
    nonisolated public static func setDefaultOutputDevice(_ deviceID: AudioDeviceID) -> Bool {
        var id = deviceID
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        return AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            size,
            &id
        ) == noErr
    }

    @discardableResult
    nonisolated public static func setVolume(_ value: Float, for deviceID: AudioDeviceID) -> Bool {
        let clamped = min(1.0, max(0.0, value))
        var scalar = clamped
        let size = UInt32(MemoryLayout<Float32>.size)

        var virtualAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &virtualAddress),
           isPropertySettable(deviceID: deviceID, address: &virtualAddress) {
            return AudioObjectSetPropertyData(deviceID, &virtualAddress, 0, nil, size, &scalar) == noErr
        }

        var channelAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &channelAddress),
           isPropertySettable(deviceID: deviceID, address: &channelAddress) {
            return AudioObjectSetPropertyData(deviceID, &channelAddress, 0, nil, size, &scalar) == noErr
        }
        return false
    }

    @discardableResult
    nonisolated public static func setMuted(_ muted: Bool, for deviceID: AudioDeviceID) -> Bool {
        var value: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address),
              isPropertySettable(deviceID: deviceID, address: &address) else {
            return false
        }
        return AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &value) == noErr
    }

    nonisolated private static func hasOutputStreams(deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        let status = AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size)
        return status == noErr && size > 0
    }

    nonisolated private static func deviceName(deviceID: AudioDeviceID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var unmanagedName: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &unmanagedName)
        guard status == noErr, let cfName = unmanagedName?.takeRetainedValue() else { return nil }
        return cfName as String
    }

    nonisolated private static func transportType(deviceID: AudioDeviceID) -> UInt32 {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value)
        return status == noErr ? value : 0
    }

    nonisolated private static func volumeInfo(deviceID: AudioDeviceID) -> (Float?, Bool) {
        var virtualAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &virtualAddress) {
            var scalar: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            let status = AudioObjectGetPropertyData(deviceID, &virtualAddress, 0, nil, &size, &scalar)
            let settable = isPropertySettable(deviceID: deviceID, address: &virtualAddress)
            return (status == noErr ? scalar : nil, settable)
        }

        var directAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &directAddress) {
            var scalar: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            let status = AudioObjectGetPropertyData(deviceID, &directAddress, 0, nil, &size, &scalar)
            let settable = isPropertySettable(deviceID: deviceID, address: &directAddress)
            return (status == noErr ? scalar : nil, settable)
        }

        return (nil, false)
    }

    nonisolated private static func muteState(deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &address) else { return false }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &muted) == noErr else {
            return false
        }
        return muted != 0
    }

    nonisolated private static func isPropertySettable(
        deviceID: AudioDeviceID,
        address: inout AudioObjectPropertyAddress
    ) -> Bool {
        var settable: DarwinBoolean = false
        let status = AudioObjectIsPropertySettable(deviceID, &address, &settable)
        return status == noErr && settable.boolValue
    }
}
