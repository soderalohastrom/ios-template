# AUDIO ARCHITECTURE — iOS Implementation Guide

> **For:** `voice_ios_template/` · HuiHui iOS App  
> **Status:** Phase 1 (Audio Capture Loop Prototype) · Design in `huihui-test-suite/AUDIO_ARCHITECTURE.md`  
> **Stack:** UIKit · SwiftData (pending) · AVAudioRecorder · Convex `aware-lobster-780.convex.cloud`

---

## 1. What Exists vs. What Gets Added

### Existing (M1–M4)
- `ModernRecordingViewController` — UIKit mic button + transcript display + activity modes
- `SessionManager` — 30-min session windows, wake/stop word tracking, `WakeWordSessionContext`
- `SpeechEngineProtocol` — protocol-based speech engine with `SFSpeechEngine` / `SpeechAnalyzerEngine` fallbacks
- `ConvexManager` — sends `thoughtsCore.addThought` with `WakeWordSessionContext`
- `MobileContextCollector` — battery, audio route, location collection
- `Config.swift` — Convex URL `aware-lobster-780.convex.cloud`, wake/stop word flags

### New (Phase 1 Audio Capture Loop)
- `AudioClip` SwiftData model (persisted locally)
- `AVAudioRecorder` integration for raw audio file capture
- `AudioSyncManager` for foreground re-entry Convex sync
- `AudioClipListViewController` for clip list + sync UI
- Convex `audioClips` table + mutation

---

## 2. SwiftData Model (Device)

Add to a new file `SimpleIOSApp/AudioClip.swift`:

```swift
import Foundation
import SwiftData

@Model
final class AudioClip {
    var id: UUID
    var sourceChannel: String  // "ios_app" | "whatsapp" | "telegram" | "sms_paste" | "sendto"
    var audioFilename: String  // e.g. "2026-04-05_14-34-00_call-dr-patel.m4a"
    var transcript: String?    // STT transcript (populated after recording stops)
    var capturedAt: Date
    var cloudSynced: Bool
    var cloudSyncedAt: Date?
    var syncFingerprint: String  // SHA-256(timestamp_iso8601 + duration_seconds)
    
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
```

---

## 3. Convex Schema + File Upload

Add to `convex/schema.ts` (in a new HuiHui Convex project — see §3a below):

```typescript
import { defineSchema, defineTable } from "convex/server";
import { v } from "convex/values";

export default defineSchema({
  audioClips: defineTable({
    clipId: v.string(),                    // UUID from iOS
    sourceChannel: v.string(),             // "ios_app" | "whatsapp" | "telegram" | "sms_paste" | "sendto"
    sourceChannels: v.array(v.string()),   // merged provenance for cross-channel dedup
    audioFilename: v.string(),
    audioStorageId: v.id("_storage"),      // Convex file storage ID
    transcript: v.optional(v.string()),
    capturedAt: v.number(),                // Unix timestamp (ms) — origin time
    cloudSyncedAt: v.number(),
    syncFingerprint: v.string(),           // SHA-256(timestamp_iso8601 + duration_seconds)
    userId: v.optional(v.string()),        // Phase 2 multi-tenant
  })
    .index("by_fingerprint", ["syncFingerprint"])
    .index("by_user", ["userId"])
    .index("by_captured", ["capturedAt"]),
});
```

### 3a. Which Convex Deployment?

| Scenario | Deployment | Notes |
|----------|-----------|-------|
| **Phase 1 (keep it simple)** | Reuse `aware-lobster-780.convex.cloud` | Add `audioClips` table alongside `thoughtsCore` · no new service account needed |
| **Phase 2 (clean separation)** | New HuiHui Convex project | `npx convex init` in `kahe-wai-mana-o/` · separate service account + deployment |

**Decision needed before Phase 1.** This doc assumes reuse of `aware-lobster-780` for Phase 1. Migrate to a dedicated HuiHui deployment when `thoughtsCore` and `audioClips` divergence becomes painful.

### 3b. Convex File Storage API — Confirmed Implementation

**⚠️ Convex file attach limit: 50 MB/deployment.** At 50 clips/day × ~75 KB = ~3.75 MB/day, you'd hit that around day 13 if ALL audio lives in Convex file attach. R2/S3 signed URL path (Phase 2) is the correct long-term answer.

**Convex file storage uses a 3-step upload URL flow** (confirmed from `docs.convex.dev/file-storage/upload-files`):

```
┌──────────────────────────────────────────────────────────────────────────────┐
│  Step 1: Mutation → storage.generateUploadUrl()                              │
│  POST /api/mutation { path: "audioClips:generateUploadUrl", args: {} }       │
│  Returns: { "status": "success", "value": "https://.../api/upload/abc123" } │
│  Upload URL expires in 1 hour                                               │
├──────────────────────────────────────────────────────────────────────────────┤
│  Step 2: Direct POST to upload URL                                          │
│  POST https://.../api/upload/abc123                                         │
│  Headers: Content-Type: audio/mp4                                          │
│  Body: <raw binary M4A data>                                                │
│  Returns: { storageId: "abc123" }                                           │
├──────────────────────────────────────────────────────────────────────────────┤
│  Step 3: Mutation → save storageId to audioClips table                      │
│  POST /api/mutation { path: "audioClips:addClip", args: { storageId, ... } } │
│  Returns: audioClip record Id                                                │
└──────────────────────────────────────────────────────────────────────────────┘
```

**Key constraints:**
- Upload URL expires after **1 hour** — process immediately
- Upload `POST` timeout: **2 minutes** — fine for ~75 KB clips
- No file size limit via upload URL method (recommended)
- Convex file attach (direct) limit: **50 MB/deployment** — do NOT use `POST /api/files/upload` for bulk audio

**Phase 1 implementation for `AudioSyncManager`:**

```swift
// SimpleIOSApp/AudioSyncManager.swift
@MainActor
final class AudioSyncManager {
    static let shared = AudioSyncManager()
    private let session = URLSession.shared
    private let convexDeployment = Config.convexDeploymentURL  // "aware-lobster-780.convex.cloud"

    private init() {}

    func syncPendingClips() async {
        let pending = AudioClipPersistenceManager.shared.getUnsycnedClips()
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
        // ── Step 1: Get short-lived upload URL from Convex ──────────────────────
        let mutationURL = URL(string: "\(convexDeployment)/api/mutation")!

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

        let uploadUrlEnvelope = try JSONDecoder().decode(ConvexMutationSuccessValue<String>.self, from: urlData)
        let uploadURL = uploadUrlEnvelope.value  // e.g. "https://.../api/upload/abc123"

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
        uploadRequest.timeoutInterval = 120  // 2-minute Convex upload timeout

        let (storageData, storageResponse) = try await session.data(for: uploadRequest)
        guard let httpResp = storageResponse as? HTTPURLResponse, httpResp.statusCode == 200 else {
            throw AudioSyncError.uploadFailed("File POST to Convex upload URL failed")
        }

        // Convex returns { storageId: "..." }
        let storageResp = try JSONDecoder().decode(ConvexStorageResponse.self, from: storageData)
        let storageId = storageResp.storageId

        // ── Step 3: Save storageId to audioClips table via Convex mutation ─────
        let addClipPayload = ConvexMutationPayload(
            path: "audioClips:addClip",
            args: AudioClipMutation(
                id: clip.id.uuidString,
                sourceChannel: clip.sourceChannel,
                audioFilename: clip.audioFilename,
                audioStorageId: storageId,       // Convex storage ID, not URL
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
        guard let httpResp = saveResponse as? HTTPURLResponse, httpResp.statusCode == 200 else {
            throw AudioSyncError.uploadFailed("Failed to save audioClip record")
        }
    }
}

// MARK: - Supporting Types

struct EmptyArgs: Codable {}

struct ConvexStorageResponse: Codable {
    let storageId: String
}

struct ConvexMutationSuccessValue<T: Decodable>: Decodable {
    let status: String
    let value: T
    let logLines: [String]?
}

struct AudioClipMutation: Codable {
    let id: String
    let sourceChannel: String
    let audioFilename: String
    let audioStorageId: String   // Convex storage ID from Step 2
    let transcript: String?
    let capturedAt: Int64
    let cloudSyncedAt: Int64
    let syncFingerprint: String
}

enum AudioSyncError: Error, LocalizedError {
    case fileNotFound(String)
    case uploadFailed(String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .fileNotFound(let name): return "Audio file not found: \(name)"
        case .uploadFailed(let msg):  return "Upload failed: \(msg)"
        case .invalidResponse:        return "Invalid response from Convex"
        }
    }
}
```

**Required Convex backend additions (for CC to write):**

```typescript
// convex/audioClips.ts

// Step 1 mutation: generate short-lived upload URL
export const generateUploadUrl = mutation({
  args: {},
  handler: async (ctx) => {
    return await ctx.storage.generateUploadUrl();
  },
});

// Step 3 mutation: save audioClip record with storageId
export const addClip = mutation({
  args: {
    id: v.string(),
    sourceChannel: v.string(),
    audioFilename: v.string(),
    audioStorageId: v.id("_storage"),  // Convex storage ID type
    transcript: v.optional(v.string()),
    capturedAt: v.number(),
    cloudSyncedAt: v.number(),
    syncFingerprint: v.string(),
  },
  handler: async (ctx, args) => {
    // Check for duplicate fingerprint (cross-channel dedup)
    const existing = await ctx.db
      .query("audioClips")
      .withIndex("by_fingerprint", (q) => q.eq("syncFingerprint", args.syncFingerprint))
      .first();

    if (existing) {
      // Merge source channels instead of duplicate insert
      const updatedChannels = Array.from(
        new Set([...(existing.sourceChannels ?? [existing.sourceChannel]), args.sourceChannel])
      );
      await ctx.db.patch(existing._id, { sourceChannels: updatedChannels });
      return existing._id;
    }

    await ctx.db.insert("audioClips", {
      id: args.id,
      sourceChannel: args.sourceChannel,
      sourceChannels: [args.sourceChannel],  // all origins preserved
      audioFilename: args.audioFilename,
      audioStorageId: args.audioStorageId,
      transcript: args.transcript,
      capturedAt: args.capturedAt,
      cloudSyncedAt: args.cloudSyncedAt,
      syncFingerprint: args.syncFingerprint,
    });
  },
});
```

**Schema update for `audioClips` table — supports merged sourceChannels:**

```typescript
// Add to convex/schema.ts
audioClips: defineTable({
  id: v.string(),
  sourceChannel: v.string(),           // primary channel (first to record)
  sourceChannels: v.array(v.string()), // all channels this clip arrived from (merged)
  audioFilename: v.string(),
  audioStorageId: v.id("_storage"),   // Convex file storage ID
  transcript: v.optional(v.string()),
  capturedAt: v.number(),
  cloudSyncedAt: v.number(),
  syncFingerprint: v.string(),
  userId: v.optional(v.string()),
})
  .index("by_user", ["userId"])
  .index("by_fingerprint", ["syncFingerprint"]),
```

> **Note:** `ConvexManager.shared.addAudioClip(_:)` is NOT needed — the 3-step flow is handled entirely in `AudioSyncManager` using the existing Convex HTTP API (`/api/mutation`). `audioClips:generateUploadUrl` and `audioClips:addClip` are the two Convex mutations CC needs to write. The schema needs `audioClips` table creation in the Convex deployment.

---

## 4. Audio File Naming

```swift
func generateAudioFilename(transcript: String? = nil, sourceChannel: String = "ios_app") -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
    let timestamp = formatter.string(from: Date())
    
    var label = sourceChannel
    if let tx = transcript, !tx.isEmpty {
        // Extract first meaningful noun phrase, slugified, max 20 chars
        let words = tx.components(separatedBy: .whitespaces).prefix(4)
        label = words.joined(separator: "-").lowercased()
        if label.count > 20 { label = String(label.prefix(20)) }
    }
    
    return "\(timestamp)_\(label).m4a"
}
```

---

## 5. Fingerprint Generation

```swift
import CryptoKit

func generateSyncFingerprint(capturedAt: Date, duration: TimeInterval) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let timestamp = formatter.string(from: capturedAt)
    let input = "\(timestamp)_\(Int(duration))"
    let data = Data(input.utf8)
    let digest = SHA256.hash(data: data)
    return digest.compactMap { String(format: "%02x", $0) }.joined()
}
```

---

## 6. AVAudioRecorder Recording (ModernRecordingViewController)

The current `ModernRecordingViewController` uses `SpeechEngine` (STT). Audio file capture needs a parallel `AVAudioRecorder` path.

Add to `ModernRecordingViewController.swift`:

```swift
import AVFoundation

// MARK: - Audio File Recording (parallel to STT)

private var audioRecorder: AVAudioRecorder?
private var currentAudioFilename: String = ""
private var recordingStartTime: Date?

private func startAudioFileRecording() {
    // NOTE: Do NOT reconfigure AVAudioSession here — defer to SpeechEngine's existing session
    // to avoid conflicts with SFSpeechRecognizer's audio session setup.
    
    let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    currentAudioFilename = generateAudioFilename()
    let audioURL = documentsPath.appendingPathComponent(currentAudioFilename)
    
    let settings: [String: Any] = [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: 16000,
        AVNumberOfChannelsKey: 1,
        AVEncoderBitRateKey: 64000
    ]
    
    do {
        audioRecorder = try AVAudioRecorder(url: audioURL, settings: settings)
        audioRecorder?.record()
        recordingStartTime = Date()
        print("🎙 Audio file recording started: \(currentAudioFilename)")
    } catch {
        print("❌ AudioRecorder error: \(error)")
    }
}

private func stopAudioFileRecording() -> (filename: String, duration: TimeInterval)? {
    guard let recorder = audioRecorder, recorder.isRecording else { return nil }
    
    recorder.stop()
    let duration = recorder.currentTime
    audioRecorder = nil
    
    print("🎙 Audio file recording stopped: \(currentAudioFilename) (\(String(format: "%.1f", duration))s)")
    return (currentAudioFilename, duration)
}
```

Update `microphoneTapped()`:

```swift
@objc private func microphoneTapped() {
    if speechEngine.isRecording {
        // Stop both STT engine AND audio file recording
        let audioResult = stopAudioFileRecording()
        pendingSessionClosureTrigger = "manual_stop"
        speechEngine.stopRecording()
        
        // Persist AudioClip to SwiftData
        if let result = audioResult {
            Task { @MainActor in
                await AudioClipPersistenceManager.shared.saveClip(
                    filename: result.filename,
                    duration: result.duration,
                    transcript: currentTranscriptionText.isEmpty ? nil : currentTranscriptionText
                )
            }
        }
    } else {
        // Start both STT engine AND audio file recording
        let _ = sessionManager.startSession(
            activityMode: selectedActivityMode?.rawValue,
            mode: .manual
        )
        hasSubmittedToConvex = false
        currentTranscriptionText = ""
        transcriptTextView.text = ""
        speechEngine.startRecording()
        startAudioFileRecording()  // <-- NEW
    }
}
```

---

## 7. SwiftData Persistence

New file: `SimpleIOSApp/AudioClipPersistenceManager.swift`

```swift
import Foundation
import SwiftData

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
    
    func saveClip(filename: String, duration: TimeInterval, transcript: String?) async {
        guard let ctx = modelContext else { return }
        
        let capturedAt = Date()
        let fingerprint = generateSyncFingerprint(capturedAt: capturedAt, duration: duration)
        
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
        } catch {
            print("❌ AudioClip save error: \(error)")
        }
    }
    
    func getUnsycnedClips() -> [AudioClip] {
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
    
    func markSynced(_ clip: AudioClip) {
        clip.cloudSynced = true
        clip.cloudSyncedAt = Date()
        try? modelContext?.save()
    }
}
```

---

## 8. Foreground Re-Entry Sync

Add to `SceneDelegate.swift` (or `AppDelegate`):

```swift
func sceneDidBecomeActive(_ scene: UIScene) {
    Task { @MainActor in
        await AudioSyncManager.shared.syncPendingClips()
    }
}
```

**See Section 3b for the complete `AudioSyncManager` implementation** with the confirmed 3-step Convex file storage upload flow (`generateUploadUrl` → POST binary → `addClip` mutation).

---

## 9. Clip List UI (AudioClipListViewController)

New file: `SimpleIOSApp/AudioClipListViewController.swift`

```swift
import UIKit
import SwiftData

class AudioClipListViewController: UIViewController {
    
    private let tableView = UITableView(frame: .zero, style: .insetGrouped)
    private var clips: [AudioClip] = []
    
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Audio Clips"
        view.backgroundColor = .systemBackground
        
        tableView.delegate = self
        tableView.dataSource = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "ClipCell")
        view.addSubview(tableView)
        
        tableView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadClips()
    }
    
    private func loadClips() {
        clips = AudioClipPersistenceManager.shared.fetchAllClips()
        tableView.reloadData()
    }
    
    private func syncIndicator(for clip: AudioClip) -> String {
        clip.cloudSynced ? "✅" : "○"
    }
    
    private func sourceChannelBadge(_ channel: String) -> String {
        let emoji: String
        switch channel {
        case "ios_app": emoji = "🎙"
        case "whatsapp": emoji = "💬"
        case "telegram": emoji = "✈️"
        case "sms_paste": emoji = "📱"
        case "sendto": emoji = "📎"
        default: emoji = "📌"
        }
        return "\(emoji) \(channel)"
    }
}

extension AudioClipListViewController: UITableViewDelegate, UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        clips.count
    }
    
    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "ClipCell", for: indexPath)
        let clip = clips[indexPath.row]
        
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, HH:mm"
        let dateStr = formatter.string(from: clip.capturedAt)
        
        var content = cell.defaultContentConfiguration()
        content.text = "\(syncIndicator(for: clip)) \(dateStr)"
        content.secondaryText = "\(sourceChannelBadge(clip.sourceChannel)) • \(clip.audioFilename)"
        content.secondaryTextProperties.color = .secondaryLabel
        content.secondaryTextProperties.font = .systemFont(ofSize: 12)
        cell.contentConfiguration = content
        
        return cell
    }
    
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let clip = clips[indexPath.row]
        playClip(clip)
    }
    
    private func playClip(_ clip: AudioClip) {
        let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let fileURL = documentsPath.appendingPathComponent(clip.audioFilename)
        // Play using AVAudioPlayer if needed
        print("▶️ Playing: \(fileURL.lastPathComponent)")
    }
}
```

---

## 10. 7-Day Retention Sweep

Add to `AudioClipPersistenceManager.swift`:

```swift
func deleteExpiredClips() {
    guard let ctx = modelContext else { return }
    
    let cutoff = Date().addingTimeInterval(-7 * 24 * 60 * 60)
    
    // Only auto-delete SYNCED clips older than 7 days
    let syncedDescriptor = FetchDescriptor<AudioClip>(
        predicate: #Predicate { $0.capturedAt < cutoff && $0.cloudSynced }
    )
    
    if let expired = try? ctx.fetch(syncedDescriptor) {
        for clip in expired {
            let documentsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let fileURL = documentsPath.appendingPathComponent(clip.audioFilename)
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
```

Call from `sceneDidBecomeActive`:

```swift
func sceneDidBecomeActive(_ scene: UIScene) {
    Task { @MainActor in
        await AudioSyncManager.shared.syncPendingClips()
        AudioClipPersistenceManager.shared.deleteExpiredClips()
    }
}
```

---

## 11. 24h Pre-Delete Warning (Local Notification)

Add to `AudioClip.swift` (computed property):

```swift
var isExpiringSoon: Bool {
    let cutoff = Date().addingTimeInterval(-6 * 24 * 60 * 60) // 6 days old
    return capturedAt < cutoff && !cloudSynced
}
```

Schedule warning on save:

```swift
func scheduleExpiringWarning(for clip: AudioClip) {
    let purgeDate = clip.capturedAt.addingTimeInterval(7 * 24 * 60 * 60)
    let warningDate = purgeDate.addingTimeInterval(-24 * 60 * 60)
    
    guard warningDate > Date() else { return }
    
    let content = UNMutableNotificationContent()
    content.title = "📌 Audio Clip Expiring"
    content.body = "\"\(clip.audioFilename)\" will be deleted in 24h. Tap to open HuiHui."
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
```

---

## 12. Phase 1 Checklist

```
□ Add AudioClip SwiftData model
□ Add AudioClipPersistenceManager
□ Add AudioSyncManager (with real uploadClipToConvex — multipart/form-data to /api/files/upload)
□ Integrate AVAudioRecorder into ModernRecordingViewController
□ Integrate stopAudioFileRecording() + persist into microphoneTapped stop path
□ Add AudioClipListViewController
□ Extend ConvexManager to add addAudioClip() mutation method
□ Convex schema: audioClips table (reuse aware-lobster-780 or create new HuiHui deployment)
□ 7-day retention sweep
□ 24h pre-delete notification
□ Verify: clip recorded → appears in Convex dev dashboard
```

> **⚠️ Convex file attach limit (50 MB/deployment):** Phase 1 uses Convex file storage directly. Day 13 at 50 clips/day is the ceiling. Migrate to R2/S3 signed URLs in Phase 2 when this becomes a real constraint.

---

## 13. Key Files

| File | Purpose |
|------|---------|
| `SimpleIOSApp/AudioClip.swift` | SwiftData model |
| `SimpleIOSApp/AudioClipPersistenceManager.swift` | SwiftData CRUD + retention sweep |
| `SimpleIOSApp/AudioSyncManager.swift` | Foreground re-entry sync to Convex |
| `SimpleIOSApp/AudioClipListViewController.swift` | Clip list + sync indicator UI |
| `SimpleIOSApp/ModernRecordingViewController.swift` | AVAudioRecorder integration (additions) |
| `SimpleIOSApp/SessionManager.swift` | Already exists — keep as-is for wake/stop word sessions |
| `SimpleIOSApp/Config.swift` | Convex URL `aware-lobster-780.convex.cloud` |

## 14. Architecture Cross-Reference

| Concern | Reference |
|---------|----------|
| Full architecture + deduplication | `huihui-test-suite/AUDIO_ARCHITECTURE.md` |
| SwiftUI @main + @NSApplicationDelegateAdaptor | `huihui-test-suite/AGENTS.md` (Scotty's macOS app pattern) |
| This doc is UIKit-specific | `voice_ios_template/CLAUDE.md` |
| Convex MCP setup | `huihui-test-suite/convex/` |

---

*`🎙 ke aloha nui`*
