import Foundation
import UserNotifications

/// Guarded `UNUserNotificationCenter` wrapper for weekly digest and one-shot low-space alerts.
/// Never touches `UNUserNotificationCenter.current()` outside a bundled `.app` so CLI checks remain crash-free.
@MainActor
public final class CacheWatchNotificationService: NSObject, UNUserNotificationCenterDelegate {
    private enum Identifiers {
        static let weeklyDigest = "jp.masahikos.MacNoPocket.cacheWatch.weeklyDigest"
        static let lowSpace = "jp.masahikos.MacNoPocket.cacheWatch.lowSpace"
    }

    public var onNotificationTapped: (() -> Void)?

    public static var isNotificationCenterAvailable: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    public override init() {
        super.init()
        if Self.isNotificationCenterAvailable {
            UNUserNotificationCenter.current().delegate = self
        }
    }

    public func authorizationStatusLabel() async -> String {
        guard Self.isNotificationCenterAvailable else {
            return "未利用（CLI / 非バンドル実行）"
        }
        let status: UNAuthorizationStatus = await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                continuation.resume(returning: settings.authorizationStatus)
            }
        }
        switch status {
        case .notDetermined: return "未確認"
        case .denied: return "拒否されています"
        case .authorized: return "許可済み"
        case .provisional: return "仮許可"
        case .ephemeral: return "一時許可"
        @unknown default: return "不明"
        }
    }

    public func requestAuthorization() async -> Bool {
        guard Self.isNotificationCenterAvailable else { return false }
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    public func syncWeeklyDigestSchedule(
        settings: CacheWatchSettings,
        weeklyDeltaBytes: Int64?,
        safeCleanableBytes: Int64
    ) {
        guard Self.isNotificationCenterAvailable else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Identifiers.weeklyDigest])

        guard settings.weeklyDigestEnabled else { return }

        let content = UNMutableNotificationContent()
        content.title = "キャッシュ見張り番 — 週次まとめ"
        let cleanableText = CacheByteFormatter.formatGB(safeCleanableBytes)
        if let delta = weeklyDeltaBytes {
            let deltaText = CacheByteFormatter.formatDeltaGB(delta)
            content.body = "今週キャッシュは \(deltaText) 変化しました。安全に空けられる分は \(cleanableText) あります。"
        } else {
            content.body = "安全に空けられるキャッシュは \(cleanableText) あります。"
        }
        content.sound = .default

        var comps = DateComponents()
        comps.weekday = settings.weeklyDigestWeekday
        comps.hour = settings.weeklyDigestHour
        comps.minute = 0

        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        let request = UNNotificationRequest(
            identifier: Identifiers.weeklyDigest,
            content: content,
            trigger: trigger
        )
        center.add(request)
    }

    public func sendLowSpaceAlert(freeGB: Int, thresholdGB: Int) {
        guard Self.isNotificationCenterAvailable else { return }
        let content = UNMutableNotificationContent()
        content.title = "ストレージの空き容量がしきい値を下回りました"
        content.body = "現在の空き容量は \(freeGB) GB です（しきい値: \(thresholdGB) GB）。プレビューから安全なキャッシュを掃除できます。"
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: Identifiers.lowSpace,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let id = response.notification.request.identifier
        if id == Identifiers.weeklyDigest || id == Identifiers.lowSpace {
            Task { @MainActor [weak self] in
                self?.onNotificationTapped?()
            }
        }
        completionHandler()
    }

    nonisolated public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
