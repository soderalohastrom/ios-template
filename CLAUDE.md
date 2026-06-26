# CLAUDE.md - HuiHui STT iOS App

Voice-to-text iOS app that integrates with Convex backend for thought tracking using iOS Speech Recognition.

## Architecture

**Key Files:**
- `ViewController.swift` - Main UI + speech recognition
- `ConvexManager.swift` - API communication (@MainActor)
- `Config.swift` - Debug/production modes
- `Info.plist` - Microphone/speech permissions

**Data Flow:**
User taps mic → STT → Send to Convex → AI analysis (Hawaiian zones, todos)

**Convex Backend:** `https://flexible-cat-284.convex.cloud`
- `thoughtsCore.addThought` - Store with context
- `thoughtsCore.getProcessed` - Retrieve with AI analysis

## Development Commands

```bash
# Build/run
open HuiHuiManao.xcworkspace
xcodebuild -workspace HuiHuiManao.xcworkspace -scheme HuiHuiManao -destination 'platform=iOS Simulator,name=iPhone 15' build

# Convex
npx convex dev
npx convex dashboard
```

## Milestones

**M1 (Current):** Basic STT → Convex ✅
**M2:** Thought history UI
**M3:** Session lifecycle  
**M4:** Wake words ("HuiHui", "Pau", "Pau Hana")
**M5:** Real-time polling
**M6:** AI fields UI

## Session Context Schema

```swift
// Core
sessionId: String          // 30-minute windows
device: String?            // "iPhone iOS 17.0"
relativePosition: Int      // Position in session

// Context
activity: String?          // "Awaken", "Shower", "Commute", etc.
audioInputSource: String?  // "built-in", "airpods", "bluetooth"
batteryLevel: Float?       // 0.0-1.0

// Audio Quality  
speechConfidence: Float?   // STT confidence (0.0-1.0)
audioLevel: Float?         // Volume (-160.0 to 0.0 dB)
recordingDuration: TimeInterval?
interruptions: Int?

// Location (optional)
latitude/longitude: Double?
locationAccuracy: Double?
```

**Session ID Generation:**
```swift
let thirtyMinuteInterval = 30 * 60.0
let sessionWindow = floor(currentTime / thirtyMinuteInterval) 
let sessionId = "session-\(Int(sessionWindow))"
```

## Activity Modes (M1.5)

Six contextual STT optimization modes:
- **Awaken** (orange) - Default morning
- **Shower** (blue) - Heavy noise suppression
- **Commute** (purple) - Light noise suppression  
- **Walk/Workout** (green) - Voice isolation
- **Tea/Martini** (red) - Enhanced voice clarity
- **Goodnight** (indigo) - Evening context

## Required Permissions (Info.plist)

```xml
<key>NSMicrophoneUsageDescription</key>
<string>This app needs access to the microphone for speech-to-text functionality.</string>
<key>NSSpeechRecognitionUsageDescription</key>
<string>This app needs access to speech recognition to convert your voice to text.</string>
<key>NSLocationWhenInUseUsageDescription</key>
<string>Location provides context for voice recordings to optimize audio processing (optional).</string>
```

## Testing Checklist

- [ ] Build without warnings
- [ ] Tap mic → speak → stop → transcription appears
- [ ] Console shows thoughtId after submission
- [ ] Hawaiian zone classification works
- [ ] Todo detection works
- [ ] UI shows success/error states

## Common Issues

- Set Config.convexDeploymentURL to `https://flexible-cat-284.convex.cloud`
- Check mic/speech permissions in iOS Settings
- Use `thoughtsCore.addThought` and `thoughtsCore.getProcessed` endpoints
- Audio session may need iOS version adjustments

**Branch:** `feat/m1-stt-convex` → `main`