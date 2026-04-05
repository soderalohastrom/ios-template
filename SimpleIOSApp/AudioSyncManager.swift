import Foundation

// MARK: - Audio Sync Manager
// Handles foreground re-entry sync of AudioClips to the huihui-audio Convex deployment.
// Uses the confirmed 3-step Convex file storage upload flow:
//   1. generateUploadUrl mutation → signed URL
//   2. POST raw binary to signed URL → storageId
//   3. addClip mutation with storageId + metadata

@available(iOS 17, *)
@MainActor
final class AudioSyncManager {
    static let shared = AudioSyncManager()
    private let session = URLSession.shared

    private init() {}

    func syncPendingClips() async {
        let pending = AudioClipPersistenceManager.shared.getUnsyncedClips()
        guard !pending.isEmpty else { return }

        print("📤 Syncing \(pending.count) pending audio clip(s) to Convex...")

        for clip in pending {
            do {
                try await uploadClipToConvex(clip)
                AudioClipPersistenceManager.shared.markSynced(clip)
                print("✅ Synced: \(clip.audioFilename)")
            } catch {
                print("❌ Sync failed for \(clip.audioFilename): \(error)")
            }
        }
    }

    private func uploadClipToConvex(_ clip: AudioClip) async throws {
        let deploymentURL = Config.audioConvexDeploymentURL
        let mutationURL = URL(string: "\(deploymentURL)/api/mutation")!

        // ── Step 1: Get short-lived upload URL from Convex ──────────────────────
        let uploadUrlPayload = ConvexMutationPayload(
            path: "audioClips:generateUploadUrl",
            args: EmptyArgs(),
            format: "json"
        )

        var urlRequest = URLRequest(url: mutationURL)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONEncoder().encode(uploadUrlPayload)

        let (urlData, urlResponse) = try await session.data(for: urlRequest)
        guard let httpResp = urlResponse as? HTTPURLResponse, httpResp.statusCode == 200 else {
            throw AudioSyncError.uploadFailed("Failed to get upload URL")
        }

        let uploadUrlEnvelope = try JSONDecoder().decode(ConvexMutationSuccessGeneric<String>.self, from: urlData)
        let uploadURL = uploadUrlEnvelope.value

        // ── Step 2: POST audio file directly to upload URL ─────────────────────
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let fileURL = documentsPath.appendingPathComponent(clip.audioFilename)

        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw AudioSyncError.fileNotFound(clip.audioFilename)
        }

        let fileData = try Data(contentsOf: fileURL)

        var uploadRequest = URLRequest(url: URL(string: uploadURL)!)
        uploadRequest.httpMethod = "POST"
        uploadRequest.setValue("audio/mp4", forHTTPHeaderField: "Content-Type")
        uploadRequest.httpBody = fileData
        uploadRequest.timeoutInterval = 120 // 2-minute Convex upload timeout

        let (storageData, storageResponse) = try await session.data(for: uploadRequest)
        guard let storageHttpResp = storageResponse as? HTTPURLResponse, storageHttpResp.statusCode == 200 else {
            throw AudioSyncError.uploadFailed("File POST to Convex upload URL failed")
        }

        let storageResp = try JSONDecoder().decode(ConvexStorageResponse.self, from: storageData)

        // ── Step 3: Save storageId to audioClips table via Convex mutation ─────
        let addClipPayload = ConvexMutationPayload(
            path: "audioClips:addClip",
            args: AudioClipMutationArgs(
                clipId: clip.id.uuidString,
                sourceChannel: clip.sourceChannel,
                audioFilename: clip.audioFilename,
                audioStorageId: storageResp.storageId,
                transcript: clip.transcript,
                capturedAt: Int64(clip.capturedAt.timeIntervalSince1970 * 1000),
                cloudSyncedAt: Int64(Date().timeIntervalSince1970 * 1000),
                syncFingerprint: clip.syncFingerprint
            ),
            format: "json"
        )

        var saveRequest = URLRequest(url: mutationURL)
        saveRequest.httpMethod = "POST"
        saveRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        saveRequest.httpBody = try JSONEncoder().encode(addClipPayload)

        let (_, saveResponse) = try await session.data(for: saveRequest)
        guard let saveHttpResp = saveResponse as? HTTPURLResponse, saveHttpResp.statusCode == 200 else {
            throw AudioSyncError.uploadFailed("Failed to save audioClip record")
        }
    }
}

// MARK: - Supporting Types

struct EmptyArgs: Codable {}

struct ConvexStorageResponse: Codable {
    let storageId: String
}

struct AudioClipMutationArgs: Codable {
    let clipId: String
    let sourceChannel: String
    let audioFilename: String
    let audioStorageId: String
    let transcript: String?
    let capturedAt: Int64
    let cloudSyncedAt: Int64
    let syncFingerprint: String
    // TODO: Phase 2 — populate userId for multi-tenant isolation
}

enum AudioSyncError: Error, LocalizedError {
    case fileNotFound(String)
    case uploadFailed(String)

    var errorDescription: String? {
        switch self {
        case .fileNotFound(let name): return "Audio file not found: \(name)"
        case .uploadFailed(let msg): return "Upload failed: \(msg)"
        }
    }
}
