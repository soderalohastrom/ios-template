// SpeechEngineProtocol.swift
// Protocol-based speech engine abstraction for future/fallback engine support

import Foundation
import Speech
import AVFoundation

/// Callback-based delegate for speech engine events.
/// Using delegate (not Combine) to match UIKit ViewController pattern.
@MainActor
protocol SpeechEngineDelegate: AnyObject {
    /// Called on each partial or final transcript update
    func speechEngine(_ engine: any SpeechEngine, didUpdateTranscript text: String, isFinal: Bool)
    /// Called when confidence value updates
    func speechEngine(_ engine: any SpeechEngine, didUpdateConfidence confidence: Float)
    /// Called with audio level updates for context collection
    func speechEngine(_ engine: any SpeechEngine, didUpdateAudioLevel level: Float)
    /// Called when recording state changes
    func speechEngine(_ engine: any SpeechEngine, didChangeRecordingState isRecording: Bool)
    /// Called on error
    func speechEngine(_ engine: any SpeechEngine, didEncounterError error: Error)
}

/// Contract for swappable speech recognition engines.
@MainActor
protocol SpeechEngine: AnyObject {
    var delegate: SpeechEngineDelegate? { get set }
    var audioBufferHandler: ((AVAudioPCMBuffer, AVAudioTime) -> Void)? { get set }
    var isRecording: Bool { get }
    var engineName: String { get }

    /// Request microphone + speech recognition permissions
    func requestPermissions(completion: @escaping (Bool) -> Void)
    /// Start recording and transcribing
    func startRecording()
    /// Stop recording and finalize
    func stopRecording()
}

/// Which engine is active
enum SpeechEngineType: String {
    case sfSpeechRecognizer = "SFSpeechRecognizer"
    case speechAnalyzer = "SpeechAnalyzer"
}

// MARK: - Shared Permission Helpers
// Defined here (once) so both SFSpeechEngine and SpeechAnalyzerEngine can use them
// without redeclaration conflicts.

extension SFSpeechRecognizer {
    static func hasAuthorizationToRecognize() async -> Bool {
        await withCheckedContinuation { continuation in
            requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }
}

extension AVAudioSession {
    func hasPermissionToRecord() async -> Bool {
        await withCheckedContinuation { continuation in
            if #available(iOS 17.0, *) {
                AVAudioApplication.requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            } else {
                requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        }
    }
}
