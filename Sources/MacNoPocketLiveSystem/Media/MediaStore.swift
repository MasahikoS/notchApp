import AppKit
import CoreAudio
import Foundation
import MacNoPocketCore
import Observation

/// Manages public-API Apple Music / Spotify playback state, artwork caching,
/// and CoreAudio output routing with zero idle polling when collapsed or asleep.
@Observable
@MainActor
public final class MediaStore {
    public var track: MediaTrackSnapshot?
    public var connectionState: MediaConnectionState = .idle
    public var hasUserRequestedConnection: Bool = false
    public var outputDevices: [AudioOutputDeviceInfo] = []
    public var preferredSource: MediaSourceApp?
    /// True while the user is actively dragging the scrubber so background polls never jump the thumb.
    @ObservationIgnored public var isScrubbing: Bool = false

    @ObservationIgnored public var onStatusChanged: ((Bool, String?) -> Void)?

    @ObservationIgnored private var lastArtworkTrackKey: String?
    @ObservationIgnored private var cachedArtworkData: Data?
    @ObservationIgnored nonisolated(unsafe) private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var isPanelActive: Bool = false
    @ObservationIgnored private var isMediaTabRelevant: Bool = true
    @ObservationIgnored private var isScreenAsleep: Bool = false
    @ObservationIgnored nonisolated(unsafe) private var workspaceObservers: [NSObjectProtocol] = []
    @ObservationIgnored nonisolated(unsafe) private var powerStateObserver: NSObjectProtocol?

    public init() {
        installSleepObservers()
    }

    deinit {
        pollTask?.cancel()
        let wsCenter = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            wsCenter.removeObserver(observer)
        }
        if let powerStateObserver {
            NotificationCenter.default.removeObserver(powerStateObserver)
        }
    }

    public var currentOutputDevice: AudioOutputDeviceInfo? {
        outputDevices.first(where: \.isDefault) ?? outputDevices.first
    }

    public var palette: MediaPalette {
        MediaPalette.forTrack(track)
    }

    @ObservationIgnored private var isPreviewMode: Bool = false

    /// Injects a deterministic preview track for headless UI preview rendering without triggering AppleEvents.
    public func loadPreviewState(track: MediaTrackSnapshot, outputDevices: [AudioOutputDeviceInfo]) {
        self.isPreviewMode = true
        self.hasUserRequestedConnection = true
        self.track = track
        self.connectionState = .connected
        self.outputDevices = outputDevices
        onStatusChanged?(track.isPlaying, track.title)
    }

    public func setPanelVisible(_ visible: Bool, selectedTab: PocketTab = .media) {
        let wasRelevant = isPanelActive && isMediaTabRelevant
        isPanelActive = visible
        isMediaTabRelevant = (selectedTab == .media)
        let nowRelevant = isPanelActive && isMediaTabRelevant
        if nowRelevant && !wasRelevant {
            refreshOutputDevices()
            if !isPreviewMode && hasUserRequestedConnection {
                Task { await refreshNow() }
            }
        }
        updatePollingTask()
    }

    /// Explicit user opt-in connection (zero Automation prompts on app launch).
    public func connectAndRefresh() async {
        isPreviewMode = false
        hasUserRequestedConnection = true
        refreshOutputDevices()
        await refreshNow()
        updatePollingTask()
    }

    public func refreshOutputDevices() {
        guard !isPreviewMode else { return }
        outputDevices = SystemAudioService.outputDevices()
    }

    public func selectOutputDevice(_ deviceID: AudioDeviceID) {
        if SystemAudioService.setDefaultOutputDevice(deviceID) {
            refreshOutputDevices()
        }
    }

    public func setOutputVolume(_ value: Float) {
        guard let device = currentOutputDevice, device.isVolumeSettable else { return }
        if SystemAudioService.setVolume(value, for: device.id) {
            refreshOutputDevices()
        }
    }

    public func toggleOutputMute() {
        guard let device = currentOutputDevice else { return }
        if SystemAudioService.setMuted(!device.isMuted, for: device.id) {
            refreshOutputDevices()
        }
    }

    public func refreshNow() async {
        guard !isPreviewMode, hasUserRequestedConnection else { return }

        let running = MediaAppleScriptBridge.runningSources()
        guard !running.isEmpty else {
            track = nil
            connectionState = .noRunningPlayer
            onStatusChanged?(false, nil)
            return
        }

        let orderedSources: [MediaSourceApp]
        if let preferredSource, running.contains(preferredSource) {
            orderedSources = [preferredSource] + running.filter { $0 != preferredSource }
        } else {
            orderedSources = running
        }

        var foundPlaying: MediaTrackSnapshot?
        var foundPaused: MediaTrackSnapshot?
        var sawAutomationDenied = false
        var lastError: String?

        for source in orderedSources {
            do {
                if let snapshot = try await MediaAppleScriptBridge.fetchSnapshot(for: source) {
                    if snapshot.isPlaying {
                        foundPlaying = snapshot
                        break
                    } else if foundPaused == nil {
                        foundPaused = snapshot
                    }
                }
            } catch MediaBridgeError.automationPermissionDenied {
                sawAutomationDenied = true
            } catch MediaBridgeError.scriptExecutionFailed(let msg) {
                lastError = msg
            } catch {
                lastError = error.localizedDescription
            }
        }

        if let active = foundPlaying ?? foundPaused {
            let trackKey = "\(active.source.rawValue)|\(active.title)|\(active.artist)|\(active.album)"
            var artData: Data? = nil
            if trackKey == lastArtworkTrackKey {
                artData = cachedArtworkData
            } else {
                lastArtworkTrackKey = trackKey
                if active.source == .appleMusic {
                    cachedArtworkData = await MediaAppleScriptBridge.fetchAppleMusicArtworkData()
                } else {
                    cachedArtworkData = nil
                }
                artData = cachedArtworkData
            }

            let enriched = MediaTrackSnapshot(
                source: active.source,
                title: active.title,
                artist: active.artist,
                album: active.album,
                duration: active.duration,
                position: active.position,
                isPlaying: active.isPlaying,
                artworkPNGData: artData,
                sampledAt: active.sampledAt
            )
            if !isScrubbing {
                track = enriched
            }
            preferredSource = enriched.source
            connectionState = .connected
            onStatusChanged?(enriched.isPlaying, enriched.title)
        } else if sawAutomationDenied {
            track = nil
            connectionState = .automationDenied
            onStatusChanged?(false, nil)
        } else if let lastError, !lastError.isEmpty {
            track = nil
            connectionState = .error(lastError)
            onStatusChanged?(false, nil)
        } else {
            track = nil
            connectionState = .noRunningPlayer
            onStatusChanged?(false, nil)
        }
    }

    public func togglePlayPause() async {
        guard let source = activeSourceForControl() else { return }
        do {
            try await MediaAppleScriptBridge.togglePlayPause(for: source)
            await refreshNow()
        } catch MediaBridgeError.automationPermissionDenied {
            connectionState = .automationDenied
        } catch {
            connectionState = .error(error.localizedDescription)
        }
    }

    public func nextTrack() async {
        guard let source = activeSourceForControl() else { return }
        do {
            try await MediaAppleScriptBridge.nextTrack(for: source)
            try? await Task.sleep(nanoseconds: 180_000_000)
            await refreshNow()
        } catch MediaBridgeError.automationPermissionDenied {
            connectionState = .automationDenied
        } catch {
            connectionState = .error(error.localizedDescription)
        }
    }

    public func previousTrack() async {
        guard let source = activeSourceForControl() else { return }
        do {
            try await MediaAppleScriptBridge.previousTrack(for: source)
            try? await Task.sleep(nanoseconds: 180_000_000)
            await refreshNow()
        } catch MediaBridgeError.automationPermissionDenied {
            connectionState = .automationDenied
        } catch {
            connectionState = .error(error.localizedDescription)
        }
    }

    public func seek(to seconds: TimeInterval) async {
        guard let source = activeSourceForControl() else { return }
        if let current = track {
            // Optimistic UI update while AppleScript executes
            track = MediaTrackSnapshot(
                source: current.source,
                title: current.title,
                artist: current.artist,
                album: current.album,
                duration: current.duration,
                position: seconds,
                isPlaying: current.isPlaying,
                artworkPNGData: current.artworkPNGData,
                sampledAt: Date()
            )
        }
        do {
            try await MediaAppleScriptBridge.seek(to: seconds, for: source)
            await refreshNow()
        } catch MediaBridgeError.automationPermissionDenied {
            connectionState = .automationDenied
        } catch {
            connectionState = .error(error.localizedDescription)
        }
    }

    public func openSourceApp(_ source: MediaSourceApp) {
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: source.rawValue) {
            NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private func activeSourceForControl() -> MediaSourceApp? {
        if let source = track?.source { return source }
        if let preferredSource, MediaAppleScriptBridge.runningSources().contains(preferredSource) {
            return preferredSource
        }
        return MediaAppleScriptBridge.runningSources().first
    }

    private func updatePollingTask() {
        pollTask?.cancel()
        pollTask = nil

        // Strictly zero background polling when collapsed, on unrelated tabs, asleep/locked, or not opted in.
        guard !isPreviewMode, hasUserRequestedConnection, isPanelActive, isMediaTabRelevant, !isScreenAsleep else {
            return
        }

        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                await self.refreshNow()
                guard !Task.isCancelled else { break }
                let isPlaying = self.track?.isPlaying ?? false
                let sleepSpec = PowerEfficiencyMonitor.coalescedSleepParameters(
                    normalSeconds: isPlaying ? 3.0 : 6.0,
                    lowPowerSeconds: isPlaying ? 5.0 : 10.0,
                    normalToleranceRatio: 0.25
                )
                try? await Task.sleep(for: sleepSpec.duration, tolerance: sleepSpec.tolerance, clock: .continuous)
            }
        }
    }

    private func installSleepObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        let suspendNames: [Notification.Name] = [
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.willSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification
        ]
        for name in suspendNames {
            let token = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isScreenAsleep = true
                    self?.updatePollingTask()
                }
            }
            workspaceObservers.append(token)
        }

        let resumeNames: [Notification.Name] = [
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.didWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        for name in resumeNames {
            let token = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isScreenAsleep = false
                    self?.updatePollingTask()
                }
            }
            workspaceObservers.append(token)
        }

        powerStateObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name.NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updatePollingTask()
            }
        }
    }
}
