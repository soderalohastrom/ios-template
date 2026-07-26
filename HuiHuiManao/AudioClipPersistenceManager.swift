import Foundation
import SwiftData
import CryptoKit
import UserNotifications

@available(iOS 17, *)
@MainActor
final class AudioClipPersistenceManager {
    static let shared = AudioClipPersistenceManager()

    private var modelContainer: ModelContainer?
    private var modelContext: ModelContext?

    private init() {
        setupSwiftData()
    }

    private func setupSwiftData() {
        do {
            let schema = Schema([AudioClip.self])
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
            modelContainer = try ModelContainer(for: schema, configurations: [config])
            modelContext = modelContainer?.mainContext
            print("✅ SwiftData AudioClip container initialized")
        } catch {
            print("❌ SwiftData setup error: \(error)")
        }
    }

    // MARK: - CRUD

    func saveClip(filename: String, duration: TimeInterval, transcript: String?) {
        guard let ctx = modelContext else { return }

        let capturedAt = Date()
        let fingerprint = Self.generateSyncFingerprint(capturedAt: capturedAt, duration: duration)

        let clip = AudioClip(
            sourceChannel: "ios_app",
            audioFilename: filename,
            transcript: transcript,
            capturedAt: capturedAt,
            syncFingerprint: fingerprint
        )

        ctx.insert(clip)
        do {
            try ctx.save()
            print("✅ AudioClip saved: \(filename) | fingerprint: \(fingerprint.prefix(8))...")
            scheduleExpiringWarning(for: clip)
        } catch {
            print("❌ AudioClip save error: \(error)")
        }
    }

    func getUnsyncedClips() -> [AudioClip] {
        guard let ctx = modelContext else { return [] }
        let descriptor = FetchDescriptor<AudioClip>(
            predicate: #Predicate { !$0.cloudSynced },
            sortBy: [SortDescriptor(\.capturedAt, order: .forward)]
        )
        return (try? ctx.fetch(descriptor)) ?? []
    }

    func fetchAllClips() -> [AudioClip] {
        guard let ctx = modelContext else { return [] }
        let descriptor = FetchDescriptor<AudioClip>(
            sortBy: [SortDescriptor(\.capturedAt, order: .reverse)]
        )
        return (try? ctx.fetch(descriptor)) ?? []
    }

    func localFileURL(for clip: AudioClip) -> URL {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documentsPath.appendingPathComponent(clip.audioFilename)
    }

    func localFileSize(for clip: AudioClip) -> Int64? {
        let fileURL = localFileURL(for: clip)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return nil
        }

        return ((try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size]) as? NSNumber)?.int64Value
    }

    func hasValidLocalAudioFile(for clip: AudioClip) -> Bool {
        guard let size = localFileSize(for: clip) else {
            return false
        }

        return size >= Config.minimumLocalAudioClipBytes
    }

    @discardableResult
    func cleanupInvalidLocalClips() -> Int {
        guard let ctx = modelContext else { return 0 }

        let clips = fetchAllClips()
        var removedCount = 0

        for clip in clips where !hasValidLocalAudioFile(for: clip) {
            let fileURL = localFileURL(for: clip)
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try? FileManager.default.removeItem(at: fileURL)
            }

            ctx.delete(clip)
            removedCount += 1
            print("🧹 Removed invalid AudioClip row: \(clip.audioFilename)")
        }

        if removedCount > 0 {
            do {
                try ctx.save()
                print("🧹 Cleaned up \(removedCount) invalid local audio clip(s)")
            } catch {
                print("❌ AudioClip cleanup save error: \(error)")
            }
        }

        return removedCount
    }

    func markSynced(_ clip: AudioClip) {
        clip.cloudSynced = true
        clip.cloudSyncedAt = Date()
        try? modelContext?.save()
    }

    // MARK: - Retention

    func deleteExpiredClips() {
        guard let ctx = modelContext else { return }

        let cutoff = Date().addingTimeInterval(-7 * 24 * 60 * 60)

        // Only auto-delete SYNCED clips older than 7 days
        let syncedDescriptor = FetchDescriptor<AudioClip>(
            predicate: #Predicate { $0.capturedAt < cutoff && $0.cloudSynced }
        )

        if let expired = try? ctx.fetch(syncedDescriptor) {
            for clip in expired {
                let fileURL = localFileURL(for: clip)
                try? FileManager.default.removeItem(at: fileURL)
                ctx.delete(clip)
                print("🗑 Purged expired synced clip: \(clip.audioFilename)")
            }
        }

        // Escalate warning for UNSYNCED clips older than 7 days — do NOT delete
        let unsyncedDescriptor = FetchDescriptor<AudioClip>(
            predicate: #Predicate { $0.capturedAt < cutoff && !$0.cloudSynced }
        )

        if let stuckClips = try? ctx.fetch(unsyncedDescriptor), !stuckClips.isEmpty {
            print("⚠️ \(stuckClips.count) unsynced clip(s) past 7-day retention — NOT deleting")
            scheduleUnsyncedWarning(count: stuckClips.count)
        }

        try? ctx.save()
    }

    // MARK: - Notifications

    private func scheduleExpiringWarning(for clip: AudioClip) {
        let purgeDate = clip.capturedAt.addingTimeInterval(7 * 24 * 60 * 60)
        let warningDate = purgeDate.addingTimeInterval(-24 * 60 * 60)

        guard warningDate > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = "Audio Clip Expiring"
        content.body = "\"\(clip.audioFilename)\" will be deleted in 24h. Open HuiHui to sync."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: warningDate.timeIntervalSinceNow,
            repeats: false
        )

        let request = UNNotificationRequest(
            identifier: "audio-expiring-\(clip.id.uuidString)",
            content: content,
            trigger: trigger
        )

        UNUserNotificationCenter.current().add(request)
    }

    private func scheduleUnsyncedWarning(count: Int) {
        let content = UNMutableNotificationContent()
        content.title = "Unsynced Audio Clips"
        content.body = "\(count) clip(s) haven't synced and are past 7 days. Open HuiHui to retry."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "audio-unsynced-warning",
            content: content,
            trigger: nil // Deliver immediately
        )

        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - Fingerprint

    static func generateSyncFingerprint(capturedAt: Date, duration: TimeInterval) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let timestamp = formatter.string(from: capturedAt)
        let input = "\(timestamp)_\(Int(duration))"
        let data = Data(input.utf8)
        let digest = SHA256.hash(data: data)
        return digest.compactMap { String(format: "%02x", $0) }.joined()
    }
}
