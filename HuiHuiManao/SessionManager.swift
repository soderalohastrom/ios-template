// SessionManager.swift
// Manages recording sessions with wake/stop word integration

import Foundation
import CoreLocation
import AVFoundation
import UIKit

class SessionManager: NSObject {
    enum SessionMode {
        case handsFree
        case manual
    }

    // MARK: - Properties
    private var currentSessionId: String?
    private var sessionStartTime: Int64?
    private var relativePosition: Int = 0
    private var isSessionActive: Bool = false
    private var sessionChunks: [(text: String, timestamp: Int64, wakeWord: String)] = []
    private var currentSessionMode: SessionMode?
    
    // Context tracking
    private var currentActivityMode: String?
    private var sessionLocation: CLLocationCoordinate2D?
    
    // Location manager for optional context
    private lazy var locationManager: CLLocationManager = {
        let manager = CLLocationManager()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        return manager
    }()
    
    // MARK: - Public Methods
    
    /// Start a new session triggered by "Hui Hui"
    @discardableResult
    func startSession(activityMode: String? = nil, mode: SessionMode = .handsFree) -> WakeWordSessionContext {
        let now = Int64(Date().timeIntervalSince1970 * 1000)

        currentSessionId = generateSessionId(at: now, mode: mode)
        sessionStartTime = now
        relativePosition = 0
        isSessionActive = true
        sessionChunks = []
        currentActivityMode = activityMode
        currentSessionMode = mode
        
        // Request location if authorized
        requestLocationIfNeeded()
        
        print("🚀 Session started: \(currentSessionId ?? "")")
        print("   📍 Activity mode: \(activityMode ?? "none")")

        return snapshotSessionContext(wakeWord: "Hui Hui")
    }
    
    /// Create context for a thought chunk
    func createSessionContext(wakeWord: String) -> WakeWordSessionContext {
        if !isSessionActive || currentSessionId == nil || sessionStartTime == nil {
            // Auto-start session if none active
            print("⚠️ No active session - auto-starting")
            _ = startSession(mode: .manual)
        }

        guard isSessionActive,
              let sessionId = currentSessionId,
              let startTime = sessionStartTime else {
            fatalError("Session should be active after auto-start")
        }
        
        relativePosition += 1
        return buildSessionContext(
            sessionId: sessionId,
            startTime: startTime,
            relativePosition: relativePosition,
            wakeWord: wakeWord
        )
    }
    
    /// Add chunk to session history
    func addChunk(_ text: String, wakeWord: String) {
        let timestamp = Int64(Date().timeIntervalSince1970 * 1000)
        sessionChunks.append((text: text, timestamp: timestamp, wakeWord: wakeWord))
        print("📝 Chunk added to session: #\(sessionChunks.count) (\(wakeWord))")
    }
    
    /// End the current session
    func endSession() {
        guard isSessionActive else {
            print("⚠️ No active session to end")
            return
        }
        
        print("🏁 Session ended: \(currentSessionId ?? "") with \(sessionChunks.count) chunks")
        
        // Log session summary
        if !sessionChunks.isEmpty {
            print("   📊 Session summary:")
            for (index, chunk) in sessionChunks.enumerated() {
                print("     \(index + 1). [\(chunk.wakeWord)] \(chunk.text.prefix(50))...")
            }
        }
        
        // Reset session state
        currentSessionId = nil
        sessionStartTime = nil
        relativePosition = 0
        isSessionActive = false
        sessionChunks = []
        currentActivityMode = nil
        sessionLocation = nil
        currentSessionMode = nil
    }
    
    /// Pause the current session without ending it
    func pauseSession() {
        print("⏸ Session paused: \(currentSessionId ?? "")")
        // Session remains active but stops accepting new chunks
    }
    
    /// Resume a paused session
    func resumeSession() {
        guard isSessionActive else {
            print("⚠️ No session to resume - starting new session")
            startSession()
            return
        }
        print("▶️ Session resumed: \(currentSessionId ?? "")")
    }
    
    /// Update the activity mode for the current session
    func updateActivityMode(_ activityMode: String?) {
        currentActivityMode = activityMode
        print("🏃 Activity mode updated: \(activityMode ?? "none")")
    }
    
    // MARK: - Properties (Read-only)
    
    var hasActiveSession: Bool {
        return isSessionActive
    }
    
    var currentSessionChunkCount: Int {
        return sessionChunks.count
    }
    
    var sessionDuration: TimeInterval? {
        guard let startTime = sessionStartTime else { return nil }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        return TimeInterval((now - startTime) / 1000)
    }
    
    var sessionInfo: String {
        guard let sessionId = currentSessionId else {
            return "No active session"
        }
        
        let duration = sessionDuration.map { "\(Int($0))s" } ?? "unknown"
        return "\(sessionId) (\(currentSessionChunkCount) chunks, \(duration))"
    }
    
    // MARK: - Private Methods
    
    private func requestLocationIfNeeded() {
        switch locationManager.authorizationStatus {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            locationManager.requestLocation()
        default:
            print("📍 Location not authorized")
        }
    }
    
    private func getCurrentAudioRoute() -> String {
        let session = AVAudioSession.sharedInstance()
        let route = session.currentRoute
        
        for input in route.inputs {
            switch input.portType {
            case .builtInMic:
                return "built-in"
            case .bluetoothHFP, .bluetoothA2DP, .bluetoothLE:
                return "bluetooth"
            case .headsetMic:
                return "wired-headset"
            case .lineIn:
                return "line-in"
            default:
                return "other"
            }
        }
        
        return "unknown"
    }
    
    private func formatLocation(_ location: CLLocationCoordinate2D?) -> String? {
        guard let location = location else { return nil }
        return "\(location.latitude),\(location.longitude)"
    }

    private func generateSessionId(at now: Int64, mode: SessionMode) -> String {
        switch mode {
        case .handsFree:
            let thirtyMinuteInterval: Int64 = 30 * 60 * 1000
            let sessionWindow = now / thirtyMinuteInterval
            return "session-\(sessionWindow)"
        case .manual:
            return "session-\(now)-\(shortSessionSuffix())"
        }
    }

    private func shortSessionSuffix() -> String {
        String(UUID().uuidString.prefix(4)).lowercased()
    }

    private func snapshotSessionContext(wakeWord: String) -> WakeWordSessionContext {
        guard let sessionId = currentSessionId, let startTime = sessionStartTime else {
            fatalError("Cannot snapshot session context without an active session")
        }
        return buildSessionContext(
            sessionId: sessionId,
            startTime: startTime,
            relativePosition: relativePosition,
            wakeWord: wakeWord
        )
    }

    private func buildSessionContext(
        sessionId: String,
        startTime: Int64,
        relativePosition: Int,
        wakeWord: String
    ) -> WakeWordSessionContext {
        let device = UIDevice.current
        let deviceInfo = "\(device.model) iOS \(device.systemVersion)"

        device.isBatteryMonitoringEnabled = true
        let batteryLevel = device.batteryLevel > 0 ? device.batteryLevel : nil
        let audioInputSource = getCurrentAudioRoute()

        return WakeWordSessionContext(
            sessionId: sessionId,
            sessionStart: startTime,
            relativePosition: relativePosition,
            device: deviceInfo,
            location: formatLocation(sessionLocation),
            mood: currentActivityMode,
            wakeWord: wakeWord,
            isRealTime: true,
            batchGroup: nil,
            batteryLevel: batteryLevel,
            audioInputSource: audioInputSource,
            speechConfidence: nil,
            audioLevel: nil,
            recordingDuration: nil,
            interruptions: nil
        )
    }
}

// MARK: - WakeWordSessionContext Definition

/// Context information for a thought submission with wake word support
struct WakeWordSessionContext: Codable {
    let sessionId: String
    let sessionStart: Int64
    let relativePosition: Int
    let device: String?
    let location: String?
    let mood: String?
    let wakeWord: String
    let isRealTime: Bool
    let batchGroup: String?
    
    // Audio quality metrics
    let batteryLevel: Float?
    let audioInputSource: String?
    let speechConfidence: Float?
    let audioLevel: Float?
    let recordingDuration: TimeInterval?
    let interruptions: Int?
    
    // Convenience initializer for simpler usage
    init(sessionId: String,
         sessionStart: Int64,
         relativePosition: Int,
         device: String? = nil,
         location: String? = nil,
         mood: String? = nil,
         wakeWord: String,
         isRealTime: Bool = true,
         batchGroup: String? = nil,
         batteryLevel: Float? = nil,
         audioInputSource: String? = nil,
         speechConfidence: Float? = nil,
         audioLevel: Float? = nil,
         recordingDuration: TimeInterval? = nil,
         interruptions: Int? = nil) {
        
        self.sessionId = sessionId
        self.sessionStart = sessionStart
        self.relativePosition = relativePosition
        self.device = device
        self.location = location
        self.mood = mood
        self.wakeWord = wakeWord
        self.isRealTime = isRealTime
        self.batchGroup = batchGroup
        self.batteryLevel = batteryLevel
        self.audioInputSource = audioInputSource
        self.speechConfidence = speechConfidence
        self.audioLevel = audioLevel
        self.recordingDuration = recordingDuration
        self.interruptions = interruptions
    }
}

// MARK: - CLLocationManagerDelegate

extension SessionManager: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        sessionLocation = location.coordinate
        print("📍 Location updated: \(location.coordinate.latitude), \(location.coordinate.longitude)")
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("📍 Location error: \(error.localizedDescription)")
    }
    
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        print("📍 Location authorization changed: \(manager.authorizationStatus.rawValue)")
        
        if manager.authorizationStatus == .authorizedWhenInUse ||
           manager.authorizationStatus == .authorizedAlways {
            manager.requestLocation()
        }
    }
}

// MARK: - Session Analytics

extension SessionManager {
    
    /// Get analytics about the current session
    func getSessionAnalytics() -> SessionAnalytics? {
        guard let sessionId = currentSessionId,
              let startTime = sessionStartTime else {
            return nil
        }
        
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        let duration = TimeInterval((now - startTime) / 1000)
        
        let wakeWordCounts = sessionChunks.reduce(into: [String: Int]()) { counts, chunk in
            counts[chunk.wakeWord, default: 0] += 1
        }
        
        let averageChunkLength = sessionChunks.isEmpty ? 0 :
            sessionChunks.map { $0.text.count }.reduce(0, +) / sessionChunks.count
        
        return SessionAnalytics(
            sessionId: sessionId,
            duration: duration,
            chunkCount: sessionChunks.count,
            wakeWordCounts: wakeWordCounts,
            averageChunkLength: averageChunkLength,
            activityMode: currentActivityMode
        )
    }
}

// MARK: - Supporting Types

struct SessionAnalytics {
    let sessionId: String
    let duration: TimeInterval
    let chunkCount: Int
    let wakeWordCounts: [String: Int]
    let averageChunkLength: Int
    let activityMode: String?
    
    var summary: String {
        let durationStr = String(format: "%.1f", duration)
        let wakeWords = wakeWordCounts.map { "\($0.key): \($0.value)" }.joined(separator: ", ")
        return "Session \(sessionId): \(durationStr)s, \(chunkCount) chunks (\(wakeWords)), avg length: \(averageChunkLength)"
    }
}
