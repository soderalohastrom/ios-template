# Speech Engine Abstraction & Future-Proofing

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Extract speech recognition from ModernRecordingViewController into a protocol-based engine abstraction with SFSpeechRecognizer (enhanced) as default and SpeechAnalyzer (iOS 26+) as future primary, using runtime fallback.

**Architecture:** Port the `SpeechRecognitionManager` protocol pattern from the sister PoC app (`/Users/soderstrom/Workspace/speech_analyzer_app/`), adapting it for HuiHui's richer feature set (stop words, audio levels, confidence tracking, activity modes). The ViewController becomes a thin consumer that delegates all speech work to the active engine. Engine selection happens once at init via `SpeechTranscriber.isAvailable`.

**Tech Stack:** Swift, Speech framework, AVFoundation, Porcupine (wake words), Convex (backend)

---

## File Structure

| Action | Path | Responsibility |
|--------|------|---------------|
| Create | `SimpleIOSApp/SpeechEngineProtocol.swift` | Protocol + delegate + shared permission helpers |
| Create | `SimpleIOSApp/SFSpeechEngine.swift` | SFSpeechRecognizer implementation (enhanced with iOS 13-16 features) |
| Create | `SimpleIOSApp/SpeechAnalyzerEngine.swift` | iOS 26+ SpeechAnalyzer/SpeechTranscriber implementation |
| Modify | `SimpleIOSApp/ModernRecordingViewController.swift` | Remove inline speech code, consume engine via protocol |
| Modify | `SimpleIOSApp/Config.swift` | Add speech engine config (on-device preference, etc.) |

**Files NOT touched** (already clean, well-separated):
- `StopWordParser.swift` - stays as-is, called by ViewController after receiving transcript
- `WakeWordManager.swift` - stays as-is, independent Porcupine layer
- `SessionManager.swift` - stays as-is, session lifecycle
- `MobileContextCollector.swift` - stays as-is, context gathering
- `ConvexManager.swift` - stays as-is, backend communication

---

### Task 1: Create SpeechEngineProtocol

**Files:**
- Create: `SimpleIOSApp/SpeechEngineProtocol.swift`

This file contains the protocol, delegate, and shared permission helper extensions (defined once to avoid redeclaration conflicts between engine files).

- [ ] **Step 1: Create the protocol file**

```swift
// SpeechEngineProtocol.swift
// Protocol-based speech engine abstraction for future/fallback engine support

import Foundation
import Speech
import AVFoundation

/// Callback-based delegate for speech engine events.
/// Using delegate (not Combine) to match UIKit ViewController pattern.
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
protocol SpeechEngine: AnyObject {
    var delegate: SpeechEngineDelegate? { get set }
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
            requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }
}
```

- [ ] **Step 2: Verify it compiles**

Run: `xcodebuild -project SimpleIOSApp.xcodeproj -scheme SimpleIOSApp -destination 'platform=iOS Simulator,name=iPhone 16' build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED (or file not yet in target -- add to Xcode project if needed)

- [ ] **Step 3: Commit**

```bash
git add SimpleIOSApp/SpeechEngineProtocol.swift
git commit -m "feat(speech): add SpeechEngine protocol with delegate and shared permission helpers"
```

---

### Task 2: Create SFSpeechEngine (Enhanced Fallback)

**Files:**
- Create: `SimpleIOSApp/SFSpeechEngine.swift`
- Reference: `SimpleIOSApp/ModernRecordingViewController.swift:459-537` (current inline speech code)
- Reference: `/Users/soderstrom/Workspace/speech_analyzer_app/SpeechAnalyzerApp/SFSpeechManager.swift`

Extract the current speech recognition logic from ModernRecordingViewController into this class, then enhance with modern SFSpeechRecognizer features.

- [ ] **Step 1: Create SFSpeechEngine with extracted logic**

```swift
// SFSpeechEngine.swift
// SFSpeechRecognizer-based engine (iOS 10+, enhanced with iOS 13-16 features)

import Foundation
import Speech
import AVFoundation

class SFSpeechEngine: NSObject, SpeechEngine, SFSpeechRecognizerDelegate {

    weak var delegate: SpeechEngineDelegate?
    private(set) var isRecording = false
    let engineName = "SFSpeechRecognizer"

    private let speechRecognizer: SFSpeechRecognizer
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()

    /// Prefer on-device recognition when available (iOS 13+)
    var prefersOnDevice: Bool = true

    init(locale: Locale = Locale(identifier: "en-US")) {
        guard let recognizer = SFSpeechRecognizer(locale: locale) ?? SFSpeechRecognizer() else {
            fatalError("SFSpeechRecognizer unavailable for locale \(locale.identifier) and default locale")
        }
        self.speechRecognizer = recognizer
        super.init()
        self.speechRecognizer.delegate = self
    }

    // MARK: - SpeechEngine

    func requestPermissions(completion: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            guard authStatus == .authorized else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                DispatchQueue.main.async { completion(granted) }
            }
        }
    }

    func startRecording() {
        guard !isRecording else { return }

        // Cancel any in-flight task
        recognitionTask?.cancel()
        recognitionTask = nil

        do {
            let audioSession = AVAudioSession.sharedInstance()
            try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            delegate?.speechEngine(self, didEncounterError: error)
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true

        // iOS 13+: prefer on-device when available
        if #available(iOS 13, *) {
            request.requiresOnDeviceRecognition = prefersOnDevice && speechRecognizer.supportsOnDeviceRecognition
        }

        // iOS 16+: automatic punctuation
        if #available(iOS 16, *) {
            request.addsPunctuation = true
        }

        // iOS 14+: task hint for dictation
        if #available(iOS 14, *) {
            request.taskHint = .dictation
        }

        self.recognitionRequest = request

        recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if let result = result {
                    let text = result.bestTranscription.formattedString
                    let confidence = result.bestTranscription.segments.last?.confidence ?? 0.0

                    self.delegate?.speechEngine(self, didUpdateTranscript: text, isFinal: result.isFinal)
                    self.delegate?.speechEngine(self, didUpdateConfidence: confidence)
                }

                if error != nil || result?.isFinal == true {
                    self.stopRecording()
                }
            }
        }

        // Install audio tap
        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            guard let self = self else { return }
            request.append(buffer)

            // Calculate audio level
            if let channelData = buffer.floatChannelData?[0] {
                let level = 20.0 * log10(abs(channelData.pointee))
                DispatchQueue.main.async {
                    self.delegate?.speechEngine(self, didUpdateAudioLevel: level)
                }
            }
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isRecording = true
            delegate?.speechEngine(self, didChangeRecordingState: true)
        } catch {
            delegate?.speechEngine(self, didEncounterError: error)
        }
    }

    func stopRecording() {
        guard isRecording else { return }

        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask = nil

        isRecording = false
        delegate?.speechEngine(self, didChangeRecordingState: false)
    }

    // MARK: - SFSpeechRecognizerDelegate

    func speechRecognizer(_ speechRecognizer: SFSpeechRecognizer, availabilityDidChange available: Bool) {
        if !available && isRecording {
            stopRecording()
        }
    }
}
```

- [ ] **Step 2: Verify it compiles**

Run: `xcodebuild -project SimpleIOSApp.xcodeproj -scheme SimpleIOSApp -destination 'platform=iOS Simulator,name=iPhone 16' build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED

- [ ] **Step 3: Commit**

```bash
git add SimpleIOSApp/SFSpeechEngine.swift
git commit -m "feat(speech): add SFSpeechEngine with iOS 13-16 enhancements (on-device, punctuation, dictation hint)"
```

---

### Task 3: Create SpeechAnalyzerEngine (iOS 26+ Future Engine)

**Files:**
- Create: `SimpleIOSApp/SpeechAnalyzerEngine.swift`
- Reference: `/Users/soderstrom/Workspace/speech_analyzer_app/SpeechAnalyzerApp/SpeechAnalyzerManager.swift`

Port the PoC's SpeechAnalyzerManager, adapting it to conform to `SpeechEngine` protocol (delegate-based instead of @Published). Guarded with `#if swift(>=6.2)` since SpeechAnalyzer APIs ship with Swift 6.2 / Xcode 26.

**Important:** Permission helper extensions are defined in `SpeechEngineProtocol.swift` -- do NOT redefine them here.

- [ ] **Step 1: Create SpeechAnalyzerEngine**

```swift
// SpeechAnalyzerEngine.swift
// iOS 26+ SpeechAnalyzer/SpeechTranscriber engine
//
// SpeechAnalyzer APIs require iOS 26 SDK (Xcode 26 / Swift 6.2).
// This file compiles as empty on older toolchains.
// Remove the #if guard when Xcode 26 is the minimum supported toolchain.

import Foundation
import Speech
import AVFoundation

#if swift(>=6.2)

@available(iOS 26.0, *)
@MainActor
class SpeechAnalyzerEngine: NSObject, SpeechEngine {

    weak var delegate: SpeechEngineDelegate?
    private(set) var isRecording = false
    let engineName = "SpeechAnalyzer"

    private var analyzer: SpeechAnalyzer?
    private var transcriber: SpeechTranscriber?
    private var audioEngine: AVAudioEngine?
    private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    private var analysisTask: Task<Void, Never>?
    private var resultsTask: Task<Void, Never>?
    private var audioConverter: AVAudioConverter?
    private var targetFormat: AVAudioFormat?

    private let locale: Locale

    init(locale: Locale = Locale(identifier: "en-US")) {
        self.locale = locale
        super.init()
    }

    // MARK: - SpeechEngine

    func requestPermissions(completion: @escaping (Bool) -> Void) {
        Task {
            let speechOK = await SFSpeechRecognizer.hasAuthorizationToRecognize()
            let micOK = await AVAudioSession.sharedInstance().hasPermissionToRecord()
            completion(speechOK && micOK)
        }
    }

    func startRecording() {
        guard !isRecording else { return }

        Task {
            do {
                try startAudioSession()
                try await setupAnalyzerIfNeeded()
                try startAudioEngine()
                isRecording = true
                delegate?.speechEngine(self, didChangeRecordingState: true)
            } catch {
                delegate?.speechEngine(self, didEncounterError: error)
            }
        }
    }

    func stopRecording() {
        guard isRecording else { return }

        isRecording = false

        if let audioEngine = audioEngine, audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }

        inputContinuation?.finish()
        inputContinuation = nil

        delegate?.speechEngine(self, didChangeRecordingState: false)
    }

    // MARK: - Private

    private func setupAnalyzerIfNeeded() async throws {
        if analyzer != nil { return }

        guard SpeechTranscriber.isAvailable else {
            throw NSError(domain: "SpeechAnalyzerEngine", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "SpeechTranscriber unavailable on this device"])
        }

        guard let supportedLocale = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw NSError(domain: "SpeechAnalyzerEngine", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "Locale \(locale.identifier) not supported by SpeechTranscriber"])
        }

        let transcriber = SpeechTranscriber(locale: supportedLocale, preset: .progressiveTranscription)

        // Download assets if needed
        if let installRequest = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await installRequest.downloadAndInstall()
        }

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        self.transcriber = transcriber
        self.analyzer = analyzer

        let targetFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
        self.targetFormat = targetFormat
        try await analyzer.prepareToAnalyze(in: targetFormat)

        let (inputStream, inputBuilder) = AsyncStream.makeStream(of: AnalyzerInput.self)
        inputContinuation = inputBuilder

        analysisTask = Task { [weak self] in
            do {
                let lastSampleTime = try await analyzer.analyzeSequence(inputStream)
                try await analyzer.finalize(through: lastSampleTime)
            } catch {
                guard let self = self else { return }
                self.delegate?.speechEngine(self, didEncounterError: error)
            }
        }

        resultsTask = Task { [weak self] in
            do {
                for try await result in transcriber.results {
                    guard let self = self else { return }
                    let text = result.text.description
                    self.delegate?.speechEngine(self, didUpdateTranscript: text, isFinal: false)
                }
            } catch {
                guard let self = self else { return }
                self.delegate?.speechEngine(self, didEncounterError: error)
            }
        }
    }

    private func startAudioSession() throws {
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.record, mode: .measurement, options: .duckOthers)
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
    }

    private func startAudioEngine() throws {
        let audioEngine = AVAudioEngine()
        let inputNode = audioEngine.inputNode
        let inputFormat = inputNode.outputFormat(forBus: 0)

        // Convert audio format if needed for SpeechAnalyzer
        if let targetFormat = targetFormat {
            let needsConversion = inputFormat.sampleRate != targetFormat.sampleRate ||
                inputFormat.channelCount != targetFormat.channelCount ||
                inputFormat.commonFormat != targetFormat.commonFormat
            if needsConversion {
                audioConverter = AVAudioConverter(from: inputFormat, to: targetFormat)
            }
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            guard let self = self else { return }

            // Audio level reporting
            if let channelData = buffer.floatChannelData?[0] {
                let level = 20.0 * log10(abs(channelData.pointee))
                DispatchQueue.main.async {
                    self.delegate?.speechEngine(self, didUpdateAudioLevel: level)
                }
            }

            // Convert format if needed, then feed to analyzer
            let inputBuffer: AVAudioPCMBuffer
            if let converter = self.audioConverter, let targetFormat = self.targetFormat,
               let converted = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: buffer.frameCapacity) {
                var error: NSError?
                let inputBlock: AVAudioConverterInputBlock = { _, outStatus in
                    outStatus.pointee = .haveData
                    return buffer
                }
                converter.convert(to: converted, error: &error, withInputFrom: inputBlock)
                if error != nil { return }
                inputBuffer = converted
            } else {
                inputBuffer = buffer
            }

            let input = AnalyzerInput(buffer: inputBuffer)
            self.inputContinuation?.yield(input)
        }

        audioEngine.prepare()
        try audioEngine.start()
        self.audioEngine = audioEngine
    }
}

#endif // swift(>=6.2)
```

- [ ] **Step 2: Verify it compiles on current Xcode (file body compiled out)**

Run: `xcodebuild -project SimpleIOSApp.xcodeproj -scheme SimpleIOSApp -destination 'platform=iOS Simulator,name=iPhone 16' build 2>&1 | tail -5`
Expected: BUILD SUCCEEDED (entire class compiled out by `#if swift(>=6.2)`)

- [ ] **Step 3: Commit**

```bash
git add SimpleIOSApp/SpeechAnalyzerEngine.swift
git commit -m "feat(speech): add SpeechAnalyzerEngine for iOS 26+ (guarded with #if swift(>=6.2))"
```

---

### Task 4: Add Engine Config to Config.swift

**Files:**
- Modify: `SimpleIOSApp/Config.swift`

- [ ] **Step 1: Add speech engine configuration**

Add after the Stop Word Configuration section:

```swift
// MARK: - Speech Engine Configuration

/// Prefer on-device speech recognition (private, works offline, slightly less accurate)
static let preferOnDeviceSpeech = true

/// Locale for speech recognition
static let speechLocale = Locale(identifier: "en-US")
```

- [ ] **Step 2: Commit**

```bash
git add SimpleIOSApp/Config.swift
git commit -m "feat(config): add speech engine preferences (on-device, locale)"
```

---

### Task 5: Refactor ModernRecordingViewController to Use SpeechEngine

**Files:**
- Modify: `SimpleIOSApp/ModernRecordingViewController.swift`

This is the biggest task. We're replacing ~140 lines of inline speech code with ~30 lines of engine setup + delegate conformance.

**Critical notes from review:**
- `isRecording` at line 101 is a ViewController UI property -- do NOT remove it. Only remove the four speech-specific properties at lines 96-99.
- The `.sendChunk` restart path must reset ViewController state (`hasSubmittedToConvex`, `currentTranscriptionText`, `speechConfidence`) and call `mobileContextCollector.startRecordingSession()` before restarting the engine.
- `updateTranscript(with:)` at line 556 becomes dead code after this refactor -- delete it. Keep `updateTranscriptDisplay(_:)` at line 561.

- [ ] **Step 1: Replace speech properties (lines ~96-99 ONLY)**

Remove these four lines:
```swift
private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
private var recognitionTask: SFSpeechRecognitionTask?
private let audioEngine = AVAudioEngine()
```

Replace with:
```swift
// MARK: - Speech Engine (protocol-based, supports future SpeechAnalyzer)
private var speechEngine: (any SpeechEngine)!
```

**Keep** `private var isRecording = false` at line 101 -- this is the ViewController's UI state property, set by the delegate callback.

- [ ] **Step 2: Add engine factory method**

Add after the property declarations:

```swift
/// Creates the best available speech engine with runtime fallback
private static func createSpeechEngine() -> any SpeechEngine {
    #if swift(>=6.2)
    if #available(iOS 26.0, *) {
        if SpeechTranscriber.isAvailable {
            print("Using SpeechAnalyzer engine (iOS 26+)")
            return SpeechAnalyzerEngine(locale: Config.speechLocale)
        }
    }
    #endif
    // Fallback to enhanced SFSpeechRecognizer
    let engine = SFSpeechEngine(locale: Config.speechLocale)
    engine.prefersOnDevice = Config.preferOnDeviceSpeech
    print("Using SFSpeechRecognizer engine (enhanced)")
    return engine
}
```

- [ ] **Step 3: Update viewDidLoad -- replace `requestPermissions()` with engine setup**

In `viewDidLoad()`, replace `requestPermissions()` with:

```swift
setupSpeechEngine()
```

Add the setup method:

```swift
private func setupSpeechEngine() {
    speechEngine = Self.createSpeechEngine()
    speechEngine.delegate = self
    speechEngine.requestPermissions { [weak self] granted in
        if !granted {
            self?.showPermissionAlert(
                title: "Speech Permissions",
                message: "Please enable microphone and speech recognition in Settings."
            )
        }
    }
}
```

- [ ] **Step 4: Replace microphoneTapped and remove old startRecording/stopRecording**

Remove the entire `startRecording()` method (lines ~460-537) and `stopRecording()` method (lines ~539-554).

Replace `microphoneTapped()`:

```swift
@objc private func microphoneTapped() {
    if speechEngine.isRecording {
        speechEngine.stopRecording()
    } else {
        hasSubmittedToConvex = false
        currentTranscriptionText = ""
        speechConfidence = 0.0
        transcriptTextView.text = ""
        mobileContextCollector.startRecordingSession()
        speechEngine.startRecording()
    }
}
```

- [ ] **Step 5: Remove old permission methods**

Remove `requestPermissions()` (lines ~422-436) and `requestMicrophonePermission()` (lines ~438-446). Keep `showPermissionAlert()`.

- [ ] **Step 6: Delete dead `updateTranscript(with:)` method**

Remove `updateTranscript(with:)` at line ~556 (identical to `updateTranscriptDisplay`, now orphaned). Keep `updateTranscriptDisplay(_:)`.

- [ ] **Step 7: Add SpeechEngineDelegate conformance**

Add extension at bottom of file (before the WakeWordManagerDelegate extension):

```swift
// MARK: - SpeechEngineDelegate

extension ModernRecordingViewController: SpeechEngineDelegate {

    func speechEngine(_ engine: any SpeechEngine, didUpdateTranscript text: String, isFinal: Bool) {
        processTranscriptionForStopWords(text)
    }

    func speechEngine(_ engine: any SpeechEngine, didUpdateConfidence confidence: Float) {
        speechConfidence = confidence
    }

    func speechEngine(_ engine: any SpeechEngine, didUpdateAudioLevel level: Float) {
        mobileContextCollector.updateAudioLevel(level)
    }

    func speechEngine(_ engine: any SpeechEngine, didChangeRecordingState isRecording: Bool) {
        self.isRecording = isRecording
        updateRecordingUI(recording: isRecording)

        // When recording stops, submit to Convex if we haven't already
        if !isRecording && !currentTranscriptionText.isEmpty && !hasSubmittedToConvex {
            sendTranscriptionToConvex(currentTranscriptionText)
            hasSubmittedToConvex = true
        }
    }

    func speechEngine(_ engine: any SpeechEngine, didEncounterError error: Error) {
        print("Speech engine error (\(engine.engineName)): \(error)")
    }
}
```

- [ ] **Step 8: Update the wake word handler to use engine**

Replace `huiHuiDetected()`:

```swift
func huiHuiDetected() {
    print("'Hui Hui' detected - starting recording session")
    let _ = sessionManager.startSession(activityMode: selectedActivityMode?.rawValue)
    DispatchQueue.main.async { [weak self] in
        guard let self = self, !self.speechEngine.isRecording else { return }
        self.microphoneTapped()
    }
}
```

Note: The `!self.speechEngine.isRecording` guard prevents stopping an active recording if the wake word fires mid-speech.

- [ ] **Step 9: Update processTranscriptionForStopWords to use engine**

Replace the `.sendChunk` case:

```swift
case .sendChunk:
    print("'Pau' detected - sending chunk and continuing")
    currentTranscriptionText = result.cleanedText
    updateTranscriptDisplay(result.cleanedText)
    sendTranscriptionToConvex(result.cleanedText)
    sessionManager.addChunk(result.cleanedText, wakeWord: "Pau")
    // Stop, reset state, restart for next chunk
    speechEngine.stopRecording()
    hasSubmittedToConvex = false
    currentTranscriptionText = ""
    speechConfidence = 0.0
    mobileContextCollector.startRecordingSession()
    speechEngine.startRecording()
```

Replace the `.endSession` case:

```swift
case .endSession:
    print("'Pau Hana' detected - ending session")
    currentTranscriptionText = result.cleanedText
    updateTranscriptDisplay(result.cleanedText)
    if !result.cleanedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        sendTranscriptionToConvex(result.cleanedText)
        sessionManager.addChunk(result.cleanedText, wakeWord: "Pau Hana")
    }
    sessionManager.endSession()
    speechEngine.stopRecording()
```

- [ ] **Step 10: Build and verify**

Run: `xcodebuild -project SimpleIOSApp.xcodeproj -scheme SimpleIOSApp -destination 'platform=iOS Simulator,name=iPhone 16' build 2>&1 | tail -10`
Expected: BUILD SUCCEEDED

- [ ] **Step 11: Commit**

```bash
git add SimpleIOSApp/ModernRecordingViewController.swift
git commit -m "refactor(speech): extract speech recognition into SpeechEngine protocol

ViewController is now a thin consumer. SFSpeechEngine enhanced with
on-device recognition (iOS 13), auto-punctuation (iOS 16), and
dictation hints (iOS 14). SpeechAnalyzerEngine ready for iOS 26
behind #if swift(>=6.2) guard."
```

---

## Behavioral Changes (Documented)

These are intentional improvements, not regressions:

1. **Auto-punctuation** (iOS 16+): Transcripts now include punctuation automatically via `addsPunctuation = true`.
2. **On-device preference**: Speech recognition defaults to on-device when hardware supports it (private, offline-capable).
3. **Dictation task hint**: Recognition tuned for natural dictation rather than search/commands.
4. **isFinal handling**: The old code had a confusing `isFinal → hasSubmittedToConvex = true` suppression that prevented the stopRecording path from submitting. The new delegate-based flow is cleaner: `didChangeRecordingState(false)` submits if not already submitted by stop words. Same result, clearer logic.

## Summary of Changes

| Before | After |
|--------|-------|
| Speech recognition inline in ViewController (~140 lines) | Protocol-based engine behind `SpeechEngine` interface |
| Basic SFSpeechRecognizer (iOS 10 era) | Enhanced with on-device (iOS 13), punctuation (iOS 16), dictation hints (iOS 14) |
| No path to SpeechAnalyzer | `SpeechAnalyzerEngine` ready for iOS 26, guarded for current toolchain |
| No runtime fallback | Factory method with `SpeechTranscriber.isAvailable` check |
| ViewController owns audio session, engine, taps | Engine owns its internals, ViewController gets delegate callbacks |

## What Stays Unchanged

- **StopWordParser** -- still called by ViewController on transcript updates
- **WakeWordManager** -- independent Porcupine layer, triggers mic via delegate
- **SessionManager** -- session lifecycle untouched
- **MobileContextCollector** -- receives audio levels via delegate passthrough
- **ConvexManager** -- receives transcripts same as before
- **All UI code** -- mic button, activity modes, pulse animation unchanged
