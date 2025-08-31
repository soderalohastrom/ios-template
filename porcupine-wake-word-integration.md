# Porcupine Wake Word + STT Stop Word Integration Guide for Kahe Wai Mana'o iOS App

## Overview
This guide provides comprehensive instructions for integrating Picovoice Porcupine wake word detection for "Hui Hui" activation, combined with native Swift STT stream parsing for "Pau" and "Pau Hana" stop words. This hybrid approach optimizes battery life by only using Porcupine for the primary wake word.

## Architecture Overview

### Wake Word Strategy
- **"Hui Hui"** → Porcupine wake word detection (always listening)
- **"Pau"** → STT stream parsing (acts as comma, sends chunk)
- **"Pau Hana"** → STT stream parsing (ends session, like "over and out")

This approach means Porcupine only needs to detect one wake word, reducing battery consumption while leveraging the already-running STT for stop word detection.

## Prerequisites

### 1. Picovoice Setup (Already Complete ✅)
- Custom wake word file: `Hui-Hui_en_ios_v3_0_0.ppn` (at project root)
- Access Key from Picovoice Console (needed)

### 2. Project Setup

#### Add CocoaPods
```bash
cd /Users/soderstrom/Documents/kahe-wai-mana-o/voice_ios_template
# Create Podfile
cat > Podfile << 'EOF'
platform :ios, '13.0'
use_frameworks!

target 'SimpleIOSApp' do
  pod 'Porcupine-iOS', '~> 3.0.0'
end
EOF

# Install pods
pod install
```

**IMPORTANT**: After pod install, use `SimpleIOSApp.xcworkspace` instead of `.xcodeproj`

#### Update Info.plist
Add background mode for audio (for background wake word detection):
```xml
<key>UIBackgroundModes</key>
<array>
    <string>audio</string>
</array>
```

## Implementation Instructions for Claude Code

### Phase 1: Core Wake Word Manager (Porcupine for "Hui Hui" only)

#### 1.1 Create `WakeWordManager.swift`
```swift
// Path: SimpleIOSApp/WakeWordManager.swift
// Handles Porcupine wake word detection for "Hui Hui" only

import Foundation
import Porcupine
import AVFoundation

protocol WakeWordManagerDelegate: AnyObject {
    func huiHuiDetected()
    func wakeWordManagerDidStart()
    func wakeWordManagerDidStop()
    func wakeWordManagerError(_ error: Error)
}

class WakeWordManager: NSObject {
    // MARK: - Properties
    weak var delegate: WakeWordManagerDelegate?
    
    private var porcupineManager: PorcupineManager?
    private let accessKey = "YOUR_ACCESS_KEY_HERE" // TODO: Move to Config.swift
    private var isListening = false
    
    // Audio session for background support
    private let audioSession = AVAudioSession.sharedInstance()
    
    // MARK: - Initialization
    override init() {
        super.init()
        setupAudioSession()
    }
    
    // MARK: - Audio Session Setup
    private func setupAudioSession() {
        do {
            try audioSession.setCategory(.playAndRecord, 
                                        mode: .default, 
                                        options: [.defaultToSpeaker, .allowBluetooth, .mixWithOthers])
            try audioSession.setActive(true)
        } catch {
            print("Failed to setup audio session: \(error)")
        }
    }
    
    // MARK: - Public Methods
    func startListening() {
        guard !isListening else { return }
        
        do {
            // Get path to Hui Hui keyword file
            guard let keywordPath = Bundle.main.path(forResource: "Hui-Hui_en_ios_v3_0_0", 
                                                    ofType: "ppn") else {
                throw NSError(domain: "WakeWordManager", 
                            code: 1, 
                            userInfo: [NSLocalizedDescriptionKey: "Hui Hui keyword file not found"])
            }
            
            // Create Porcupine manager for single wake word
            porcupineManager = try PorcupineManager(
                accessKey: accessKey,
                keywordPaths: [keywordPath],
                modelPath: nil, // Use default model
                sensitivities: [0.5], // Adjust sensitivity as needed
                onDetection: { [weak self] _ in
                    self?.handleHuiHuiDetection()
                },
                errorCallback: { [weak self] error in
                    self?.delegate?.wakeWordManagerError(error)
                }
            )
            
            try porcupineManager?.start()
            isListening = true
            delegate?.wakeWordManagerDidStart()
            print("✅ Wake word detection started for 'Hui Hui'")
            
        } catch {
            delegate?.wakeWordManagerError(error)
            print("❌ Failed to start wake word detection: \(error)")
        }
    }
    
    func stopListening() {
        guard isListening else { return }
        
        porcupineManager?.stop()
        porcupineManager = nil
        isListening = false
        delegate?.wakeWordManagerDidStop()
        print("⏹ Wake word detection stopped")
    }
    
    func pauseListening() {
        // Temporarily pause without deallocating
        porcupineManager?.pause()
    }
    
    func resumeListening() {
        // Resume after pause
        porcupineManager?.start()
    }
    
    // MARK: - Private Methods
    private func handleHuiHuiDetection() {
        print("🎯 'Hui Hui' detected!")
        
        // Notify delegate on main thread
        DispatchQueue.main.async { [weak self] in
            self?.delegate?.huiHuiDetected()
        }
    }
}
```

### Phase 2: STT Stop Word Parser

#### 2.1 Create `StopWordParser.swift`
```swift
// Path: SimpleIOSApp/StopWordParser.swift
// Parses STT stream for "Pau" and "Pau Hana" stop words

import Foundation

enum StopWord: String, CaseIterable {
    case pau = "pau"
    case pauHana = "pau hana"
    
    var action: SessionAction {
        switch self {
        case .pau: return .sendChunk
        case .pauHana: return .endSession
        }
    }
}

enum SessionAction {
    case sendChunk      // Send current buffer and continue
    case endSession     // Send final buffer and end session
}

class StopWordParser {
    // MARK: - Properties
    private let stopWordPatterns: [(pattern: String, word: StopWord)] = [
        ("\\bpau\\s+hana\\b", .pauHana),  // Check "pau hana" first (longer match)
        ("\\bpau\\b", .pau)                // Then check "pau" alone
    ]
    
    // MARK: - Public Methods
    
    /// Detects stop words in transcription and returns cleaned text
    /// - Parameter transcription: Raw transcription from STT
    /// - Returns: Tuple of (cleaned text, detected stop word if any)
    func parseTranscription(_ transcription: String) -> (cleanedText: String, stopWord: StopWord?) {
        let lowercased = transcription.lowercased()
        
        // Check for stop words
        for (pattern, stopWord) in stopWordPatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
                let range = NSRange(location: 0, length: lowercased.utf16.count)
                
                if let match = regex.firstMatch(in: lowercased, options: [], range: range) {
                    // Found stop word - remove it from text
                    let nsString = lowercased as NSString
                    let matchRange = match.range
                    
                    // Get text before and after the stop word
                    let beforeText = nsString.substring(to: matchRange.location)
                    let afterText = nsString.substring(from: matchRange.location + matchRange.length)
                    
                    // Combine and clean
                    let cleanedText = (beforeText + " " + afterText)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .replacingOccurrences(of: "  ", with: " ")
                    
                    return (cleanedText, stopWord)
                }
            }
        }
        
        // No stop word found
        return (transcription, nil)
    }
    
    /// Detects if text references previous thoughts
    func detectReferencesPrevious(_ text: String) -> Bool {
        let referencePatterns = [
            "\\bas\\s+i\\s+(mentioned|said|told|explained)",
            "\\breferring\\s+to\\s+(my\\s+)?previous",
            "\\blike\\s+i\\s+was\\s+saying",
            "\\bgoing\\s+back\\s+to",
            "\\bthe\\s+thing\\s+i\\s+mentioned",
            "\\bwhat\\s+i\\s+meant\\s+was",
            "\\bto\\s+clarify",
            "^(also|additionally|furthermore|moreover)\\b"
        ]
        
        let lowercased = text.lowercased()
        
        for pattern in referencePatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
                let range = NSRange(location: 0, length: lowercased.utf16.count)
                if regex.firstMatch(in: lowercased, options: [], range: range) != nil {
                    return true
                }
            }
        }
        
        return false
    }
}
```

### Phase 3: Enhanced Session Manager

#### 3.1 Create `SessionManager.swift`
```swift
// Path: SimpleIOSApp/SessionManager.swift
// Manages recording sessions with wake/stop word integration

import Foundation

class SessionManager {
    // MARK: - Properties
    private var currentSessionId: String?
    private var sessionStartTime: Int64?
    private var relativePosition: Int = 0
    private var isSessionActive: Bool = false
    private var sessionChunks: [String] = []
    
    // MARK: - Public Methods
    
    /// Start a new session triggered by "Hui Hui"
    func startSession() -> SessionContext {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        currentSessionId = "session-\(now)"
        sessionStartTime = now
        relativePosition = 0
        isSessionActive = true
        sessionChunks = []
        
        print("🚀 Session started: \(currentSessionId ?? "")")
        
        return createSessionContext(wakeWord: "Hui Hui")
    }
    
    /// Create context for a thought chunk
    func createSessionContext(wakeWord: String) -> SessionContext {
        guard isSessionActive, 
              let sessionId = currentSessionId,
              let startTime = sessionStartTime else {
            // Auto-start session if none active
            return startSession()
        }
        
        relativePosition += 1
        
        return SessionContext(
            sessionId: sessionId,
            sessionStart: startTime,
            relativePosition: relativePosition,
            location: nil, // Can be enhanced with location
            mood: nil, // Can be set from activity mode
            wakeWord: wakeWord,
            isRealTime: true,
            batchGroup: nil
        )
    }
    
    /// Add chunk to session history
    func addChunk(_ text: String) {
        sessionChunks.append(text)
    }
    
    /// End the current session
    func endSession() {
        print("🏁 Session ended: \(currentSessionId ?? "") with \(sessionChunks.count) chunks")
        currentSessionId = nil
        sessionStartTime = nil
        relativePosition = 0
        isSessionActive = false
        sessionChunks = []
    }
    
    var hasActiveSession: Bool {
        return isSessionActive
    }
    
    var currentSessionChunkCount: Int {
        return sessionChunks.count
    }
}

struct SessionContext: Codable {
    let sessionId: String
    let sessionStart: Int64
    let relativePosition: Int
    let location: String?
    let mood: String?
    let wakeWord: String
    let isRealTime: Bool
    let batchGroup: String?
}
```

### Phase 4: Integration with ModernRecordingViewController

#### 4.1 Update `ModernRecordingViewController.swift`
Add the following to your existing ModernRecordingViewController:

```swift
// MARK: - Wake Word & Stop Word Properties
private var wakeWordManager = WakeWordManager()
private var stopWordParser = StopWordParser()
private var sessionManager = SessionManager()
private var currentTranscriptionBuffer = ""
private var isListeningForStopWords = false

// UI Elements for wake word status
private let wakeWordIndicator: UIView = {
    let view = UIView()
    view.translatesAutoresizingMaskIntoConstraints = false
    view.backgroundColor = .systemGreen
    view.layer.cornerRadius = 8
    view.isHidden = true
    return view
}()

private let wakeWordLabel: UILabel = {
    let label = UILabel()
    label.translatesAutoresizingMaskIntoConstraints = false
    label.text = "Listening for 'Hui Hui'"
    label.font = .systemFont(ofSize: 12, weight: .medium)
    label.textColor = .white
    return label
}()

// MARK: - Setup Methods
// In viewDidLoad, add:
setupWakeWordDetection()

private func setupWakeWordDetection() {
    wakeWordManager.delegate = self
    
    // Add wake word indicator to UI
    view.addSubview(wakeWordIndicator)
    wakeWordIndicator.addSubview(wakeWordLabel)
    
    NSLayoutConstraint.activate([
        wakeWordIndicator.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 60),
        wakeWordIndicator.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
        wakeWordIndicator.widthAnchor.constraint(equalToConstant: 140),
        wakeWordIndicator.heightAnchor.constraint(equalToConstant: 30),
        
        wakeWordLabel.centerXAnchor.constraint(equalTo: wakeWordIndicator.centerXAnchor),
        wakeWordLabel.centerYAnchor.constraint(equalTo: wakeWordIndicator.centerYAnchor)
    ])
    
    // Start listening for "Hui Hui"
    wakeWordManager.startListening()
}

// MARK: - STT Stream Processing
// Update your existing speech recognition delegate method
private func processSpeechRecognitionResult(_ result: SFSpeechRecognitionResult) {
    let transcription = result.bestTranscription.formattedString
    
    // Update UI with full transcription
    transcriptTextView.text = transcription
    
    // If we're listening for stop words, parse the stream
    if isListeningForStopWords {
        let (cleanedText, stopWord) = stopWordParser.parseTranscription(transcription)
        
        // Update buffer with cleaned text
        currentTranscriptionBuffer = cleanedText
        
        // Handle stop word if detected
        if let stopWord = stopWord {
            handleStopWord(stopWord, withText: cleanedText)
        }
    } else {
        currentTranscriptionBuffer = transcription
    }
    
    // Store confidence if this is final
    if result.isFinal {
        let segments = result.bestTranscription.segments
        if let lastSegment = segments.last {
            speechConfidence = lastSegment.confidence
        }
    }
}

// MARK: - Stop Word Handling
private func handleStopWord(_ stopWord: StopWord, withText text: String) {
    print("🛑 Stop word detected: '\(stopWord.rawValue)'")
    
    switch stopWord.action {
    case .sendChunk:
        // "Pau" detected - send current chunk and continue
        if !text.isEmpty {
            sendThoughtToConvex(
                text: text,
                wakeWord: "Pau"
            )
            
            // Clear buffer and continue listening
            currentTranscriptionBuffer = ""
            transcriptTextView.text = ""
            
            // Flash indicator
            flashIndicator(color: .systemBlue)
        }
        
    case .endSession:
        // "Pau Hana" detected - send final chunk and end session
        if !text.isEmpty {
            sendThoughtToConvex(
                text: text,
                wakeWord: "Pau Hana"
            )
        }
        
        // Stop recording and end session
        stopRecording()
        sessionManager.endSession()
        isListeningForStopWords = false
        
        // Reset UI
        currentTranscriptionBuffer = ""
        transcriptTextView.text = ""
        
        // Flash indicator
        flashIndicator(color: .systemRed)
        
        // Resume wake word listening after a delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.wakeWordManager.resumeListening()
        }
    }
}

// MARK: - Hui Hui Wake Word Handling
private func handleHuiHuiDetection() {
    print("🎤 'Hui Hui' detected - starting recording session")
    
    // Pause wake word detection during recording
    wakeWordManager.pauseListening()
    
    // Start recording and session
    startRecording()
    _ = sessionManager.startSession()
    isListeningForStopWords = true
    
    // Update UI
    wakeWordLabel.text = "Recording... Say 'Pau' or 'Pau Hana'"
    wakeWordIndicator.backgroundColor = .systemOrange
    
    // Flash indicator
    flashIndicator(color: .systemGreen)
}

// MARK: - Convex Integration
private func sendThoughtToConvex(text: String, wakeWord: String) {
    let context = sessionManager.createSessionContext(wakeWord: wakeWord)
    sessionManager.addChunk(text)
    
    // Add activity mode as mood if selected
    var contextWithActivity = context
    if let activityMode = selectedActivityMode {
        // Note: You may need to modify SessionContext to support this
        // Or create a new context with the mood field set
    }
    
    // Detect if references previous
    let referencesPrevious = stopWordParser.detectReferencesPrevious(text)
    
    convexManager?.addThought(
        content: text,
        sessionContext: contextWithActivity,
        pauseBefore: nil,
        referencesPrevious: referencesPrevious
    ) { result in
        switch result {
        case .success(let thoughtId):
            print("✅ Thought sent with stop word '\(wakeWord)': \(thoughtId)")
            print("   Chunk #\(self.sessionManager.currentSessionChunkCount)")
        case .failure(let error):
            print("❌ Failed to send thought: \(error)")
        }
    }
}

// MARK: - UI Helpers
private func flashIndicator(color: UIColor) {
    let originalColor = wakeWordIndicator.backgroundColor
    
    UIView.animate(withDuration: 0.2) {
        self.wakeWordIndicator.backgroundColor = color
        self.wakeWordIndicator.transform = CGAffineTransform(scaleX: 1.1, y: 1.1)
    } completion: { _ in
        UIView.animate(withDuration: 0.2) {
            self.wakeWordIndicator.backgroundColor = originalColor
            self.wakeWordIndicator.transform = .identity
        }
    }
}

// MARK: - WakeWordManagerDelegate
extension ModernRecordingViewController: WakeWordManagerDelegate {
    func huiHuiDetected() {
        handleHuiHuiDetection()
    }
    
    func wakeWordManagerDidStart() {
        wakeWordIndicator.isHidden = false
        wakeWordIndicator.backgroundColor = .systemGreen
        wakeWordLabel.text = "Listening for 'Hui Hui'"
    }
    
    func wakeWordManagerDidStop() {
        wakeWordIndicator.backgroundColor = .systemGray
        wakeWordLabel.text = "Wake word paused"
    }
    
    func wakeWordManagerError(_ error: Error) {
        print("❌ Wake word error: \(error)")
        wakeWordIndicator.backgroundColor = .systemRed
        wakeWordLabel.text = "Error"
    }
}
```

### Phase 5: Configuration

#### 5.1 Update `Config.swift`
```swift
struct Config {
    // Existing config...
    static let convexDeploymentURL = "https://flexible-cat-284.convex.cloud"
    
    // Picovoice Configuration
    static let picovoiceAccessKey = "YOUR_PICOVOICE_ACCESS_KEY" // TODO: Replace
    static let wakeWordSensitivity: Float = 0.5 // Adjust 0-1
    
    // Stop Word Configuration
    static let enableStopWordDetection = true
    static let stopWordDebounceTime: TimeInterval = 0.5 // Prevent double detection
}
```

### Phase 6: Xcode Project Setup

#### 6.1 Add Resources
1. **Add Hui Hui keyword file**:
   - Drag `Hui-Hui_en_ios_v3_0_0.ppn` into Xcode project
   - Ensure "Copy items if needed" is checked
   - Add to target: SimpleIOSApp

2. **Verify file is in bundle**:
   - Select the .ppn file in Xcode
   - Check Target Membership includes SimpleIOSApp

## Testing Flow

### Complete User Journey
1. **App Launch**:
   - Wake word indicator shows green "Listening for 'Hui Hui'"
   - Porcupine is actively listening

2. **User says "Hui Hui"**:
   - Indicator flashes green
   - Changes to orange "Recording... Say 'Pau' or 'Pau Hana'"
   - STT starts recording
   - New session created

3. **User speaks thoughts**:
   - Transcription appears in real-time
   - Text buffer accumulates

4. **User says "Pau"**:
   - Current buffer sent to Convex with wakeWord: "Pau"
   - Indicator flashes blue
   - Buffer clears, recording continues
   - User can speak more thoughts

5. **User says "Pau Hana"**:
   - Final buffer sent to Convex with wakeWord: "Pau Hana"
   - Indicator flashes red
   - Session ends
   - Returns to "Listening for 'Hui Hui'" state

### Testing Checklist
```markdown
## Integration Testing

### Prerequisites
- [ ] Picovoice Access Key in Config.swift
- [ ] Hui-Hui_en_ios_v3_0_0.ppn in bundle
- [ ] CocoaPods installed (pod install)
- [ ] Using .xcworkspace

### Wake Word Detection
- [ ] "Hui Hui" triggers recording start
- [ ] Indicator shows correct states
- [ ] Porcupine pauses during recording

### Stop Word Detection
- [ ] "Pau" sends chunk and continues
- [ ] "Pau Hana" sends chunk and ends session
- [ ] Stop words removed from transcription
- [ ] Multiple "Pau" commands work sequentially

### Session Management
- [ ] Session ID created on "Hui Hui"
- [ ] Relative position increments per chunk
- [ ] Session ends on "Pau Hana"
- [ ] New session can start after end

### Convex Integration
- [ ] Thoughts sent with correct wakeWord field
- [ ] referencesPrevious detected correctly
- [ ] Session context includes all fields
- [ ] Chunk count tracked accurately

### Edge Cases
- [ ] Fast "Pau" repetition handled
- [ ] "Pau" at start of sentence handled
- [ ] "Pau Hana" mid-sentence handled
- [ ] Background noise doesn't trigger
```

## Performance Optimization

### Battery Management
```swift
// In WakeWordManager, add intelligent activation
func enableSmartActivation() {
    // Only listen when device is:
    // - Plugged in
    // - Above 20% battery
    // - Not in low power mode
    
    UIDevice.current.isBatteryMonitoringEnabled = true
    
    NotificationCenter.default.addObserver(
        self,
        selector: #selector(batteryStateChanged),
        name: UIDevice.batteryStateDidChangeNotification,
        object: nil
    )
}

@objc private func batteryStateChanged() {
    let batteryLevel = UIDevice.current.batteryLevel
    let batteryState = UIDevice.current.batteryState
    let isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
    
    if batteryState == .charging || 
       (batteryLevel > 0.2 && !isLowPowerMode) {
        startListening()
    } else {
        stopListening()
    }
}
```

### Sensitivity Tuning
- **"Hui Hui"**: Start at 0.5, adjust based on false positives
- Lower (0.3-0.4): Fewer false triggers, might miss some
- Higher (0.6-0.7): Better detection, more false positives

## Troubleshooting

### Common Issues

1. **"Hui Hui" not detecting**:
   - Verify .ppn file is in bundle
   - Check Access Key is valid
   - Try sensitivity 0.6-0.7
   - Test microphone permissions

2. **"Pau" not detected in STT**:
   - Check STT language is en-US
   - Verify regex patterns in StopWordParser
   - Add debug logging to parseTranscription
   - May need lowercase normalization

3. **Session not ending**:
   - Verify "Pau Hana" regex matches with space
   - Check isListeningForStopWords flag
   - Ensure stopWord.action switch handles .endSession

4. **Memory/Battery issues**:
   - Implement smart activation
   - Stop Porcupine when not needed
   - Use pauseListening instead of stop/start

## Next Steps

1. **Immediate**:
   - Add Picovoice Access Key to Config.swift
   - Test "Hui Hui" detection
   - Verify STT stop word parsing

2. **Enhancements**:
   - Add visual waveform during recording
   - Show chunk count in UI
   - Add haptic feedback for detections
   - Implement voice coaching ("Say Pau to send")

3. **Advanced**:
   - Multiple wake word profiles
   - User-trainable wake words
   - Offline mode with batch sync
   - Wake word analytics

---

*Mahalo for using this guide! The hybrid approach (Porcupine + STT parsing) provides the best balance of functionality and battery life for your Hawaiian thought-capturing app.*