import Foundation
import SwiftData

@available(iOS 17, *)
@Model
final class AudioClip {
    var id: UUID
    var sourceChannel: String  // "ios_app" | "whatsapp" | "telegram" | "sms_paste" | "sendto"
    var audioFilename: String  // e.g. "2026-04-05_14-34-00_call-dr-patel.m4a"
    var transcript: String?
    var capturedAt: Date
    var cloudSynced: Bool
    var cloudSyncedAt: Date?
    var syncFingerprint: String  // SHA-256(timestamp_iso8601 + duration_seconds)

    var isExpiringSoon: Bool {
        let cutoff = Date().addingTimeInterval(-6 * 24 * 60 * 60) // 6 days old
        return capturedAt < cutoff && !cloudSynced
    }

    init(
        id: UUID = UUID(),
        sourceChannel: String = "ios_app",
        audioFilename: String,
        transcript: String? = nil,
        capturedAt: Date = Date(),
        cloudSynced: Bool = false,
        cloudSyncedAt: Date? = nil,
        syncFingerprint: String = ""
    ) {
        self.id = id
        self.sourceChannel = sourceChannel
        self.audioFilename = audioFilename
        self.transcript = transcript
        self.capturedAt = capturedAt
        self.cloudSynced = cloudSynced
        self.cloudSyncedAt = cloudSyncedAt
        self.syncFingerprint = syncFingerprint
    }
}
