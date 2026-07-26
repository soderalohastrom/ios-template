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
        let removedCount = AudioClipPersistenceManager.shared.cleanupInvalidLocalClips()
        if removedCount > 0 {
            print("🧹 AudioSync removed \(removedCount) invalid local clip(s) before sync")
        }

        let pending = AudioClipPersistenceManager.shared.getUnsyncedClips()
        print("📤 AudioSync: \(pending.count) pending clip(s), target: \(Config.audioConvexDeploymentURL)")
        guard !pending.isEmpty else { return }

        for clip in pending {
            print("📤 Uploading: \(clip.audioFilename) | fingerprint: \(clip.syncFingerprint.prefix(8))...")
            do {
                try await uploadClipToConvex(clip)
                AudioClipPersistenceManager.shared.markSynced(clip)
                print("✅ Synced: \(clip.audioFilename)")
            } catch {
                print("❌ Sync failed for \(clip.audioFilename): \(error.localizedDescription)")
            }
        }
    }

    private func uploadClipToConvex(_ clip: AudioClip) async throws {
        let deploymentURL = Config.audioConvexDeploymentURL
        let mutationURL = URL(string: "\(deploymentURL)/api/mutation")!

        // ── Step 1: Get short-lived upload URL from Convex ──────────────────────
        print("   Step 1: generateUploadUrl → \(mutationURL)")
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
            let code = (urlResponse as? HTTPURLResponse)?.statusCode ?? -1
            let body = String(data: urlData, encoding: .utf8) ?? "n/a"
            throw AudioSyncError.uploadFailed("Step 1 failed: HTTP \(code) — \(body)")
        }

        let uploadUrlEnvelope = try JSONDecoder().decode(ConvexMutationSuccessGeneric<String>.self, from: urlData)
        let uploadURL = uploadUrlEnvelope.value
        print("   Step 1 ✅ got upload URL")

        // ── Step 2: POST audio file directly to upload URL ─────────────────────
        print("   Step 2: POST audio file to signed URL")
        let fileURL = AudioClipPersistenceManager.shared.localFileURL(for: clip)

        guard AudioClipPersistenceManager.shared.hasValidLocalAudioFile(for: clip) else {
            throw AudioSyncError.fileNotFound(clip.audioFilename)
        }

        let fileData = try Data(contentsOf: fileURL)
        print("   Step 2: file size = \(fileData.count) bytes")

        var uploadRequest = URLRequest(url: URL(string: uploadURL)!)
        uploadRequest.httpMethod = "POST"
        uploadRequest.setValue(contentType(for: fileURL), forHTTPHeaderField: "Content-Type")
        uploadRequest.httpBody = fileData
        uploadRequest.timeoutInterval = 120 // 2-minute Convex upload timeout

        let (storageData, storageResponse) = try await session.data(for: uploadRequest)
        guard let storageHttpResp = storageResponse as? HTTPURLResponse, storageHttpResp.statusCode == 200 else {
            let code = (storageResponse as? HTTPURLResponse)?.statusCode ?? -1
            let body = String(data: storageData, encoding: .utf8) ?? "n/a"
            throw AudioSyncError.uploadFailed("Step 2 failed: HTTP \(code) — \(body)")
        }

        let storageResp = try JSONDecoder().decode(ConvexStorageResponse.self, from: storageData)
        print("   Step 2 ✅ storageId = \(storageResp.storageId)")

        // ── Step 3: Save storageId to audioClips table via Convex mutation ─────
        print("   Step 3: addClip mutation with storageId")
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

        let (saveData, saveResponse) = try await session.data(for: saveRequest)
        guard let saveHttpResp = saveResponse as? HTTPURLResponse, saveHttpResp.statusCode == 200 else {
            let code = (saveResponse as? HTTPURLResponse)?.statusCode ?? -1
            let body = String(data: saveData, encoding: .utf8) ?? "n/a"
            throw AudioSyncError.uploadFailed("Step 3 failed: HTTP \(code) — \(body)")
        }
        print("   Step 3 ✅ audioClip record saved to Convex")
    }

    private func contentType(for fileURL: URL) -> String {
        switch fileURL.pathExtension.lowercased() {
        case "caf":
            return "audio/x-caf"
        case "m4a", "mp4":
            return "audio/mp4"
        case "wav":
            return "audio/wav"
        default:
            return "application/octet-stream"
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
