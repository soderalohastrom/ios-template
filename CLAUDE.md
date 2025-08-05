# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

HuiHui iOS App - A voice-to-text iOS application that integrates with Convex backend for thought tracking. The app captures speech input, converts it to text using iOS Speech Recognition, and stores the results in a Convex database with rich metadata including session context, Hawaiian cultural zones, and AI-powered emotional analysis.

## Core Architecture

### Key Components
- **ViewController.swift**: Main UI controller handling speech recognition and user interaction
- **ConvexManager.swift**: Handles all Convex API communication (mutations and queries)
- **Config.swift**: Configuration management with debug/production modes
- **Info.plist**: Contains required permissions for microphone and speech recognition

### Data Flow
1. User taps microphone → Speech recognition starts
2. Real-time transcription updates UI
3. On final result → Send to Convex via `thoughts:addThought` mutation
4. Convex processes with AI analysis (emotional context, Hawaiian zones)
5. Optional verification by fetching recent thoughts

### Convex Integration
- **Backend URL**: `https://flexible-cat-284.convex.cloud` (development)
- **Core Functions**: 
  - `thoughtsCore.addThought` - Store new thought with session context and raw transcript
  - `thoughtsCore.getProcessed` - Retrieve processed thoughts with AI analysis results
- **Session Management**: Auto-generated session IDs with relative positioning and device context
- **Wake Words**: "HuiHui" (start), "Pau" (chunk), "Pau Hana" (end) - planned for M4

## Development Commands

### Building and Running
```bash
# Open in Xcode
open SimpleIOSApp.xcodeproj

# Build from command line
xcodebuild -project SimpleIOSApp.xcodeproj -scheme SimpleIOSApp -destination 'platform=iOS Simulator,name=iPhone 15' build

# Run tests (when implemented)
xcodebuild test -project SimpleIOSApp.xcodeproj -scheme SimpleIOSApp -destination 'platform=iOS Simulator,name=iPhone 15'
```

### Convex Development
```bash
# Start Convex development server (in backend directory)
npx convex dev

# Deploy to production
npx convex deploy

# View functions
npx convex dashboard
```

## Milestone Development (Current: M1)

### M1: Basic STT → Convex (Current)
- ✅ Speech-to-text integration
- ✅ Convex API communication
- ✅ Session context creation
- 🔄 Final verification and testing

### Upcoming Milestones
- **M2**: Thought retrieval UI with history view
- **M3**: Session lifecycle management
- **M4**: Wake word detection (HuiHui, Pau, Pau Hana)
- **M5**: Real-time updates via polling
- **M6**: AI fields surfacing (emotional context, Hawaiian zones)

## Data Models

### Core Request/Response Types
- **AddThoughtRequest**: content, rawTranscript?, sessionContext, pauseBefore?, referencesPrevious?
- **SessionContext**: sessionId, sessionStart, relativePosition, location?, device?, mood?, wakeWord, isRealTime, activity?, companionCount?, audioEnvironment?, emotionalTrigger?
- **ConvexThought**: Full thought object with AI analysis fields
- **GetProcessedThoughtsRequest**: sessionId?, zone?, isTodo?, limit?

### AI Processing Fields (Available Now)
- hawaiianZone ("Mauka", "Kula", "Makai", "Kapu") with zoneConfidence
- isTodo, todoConfidence, todoAction, todoDeadline
- pauseBefore, referencesPrevious

## Key Implementation Notes

### Permissions Required
- NSMicrophoneUsageDescription: "This app needs access to the microphone for speech-to-text functionality."
- NSSpeechRecognitionUsageDescription: "This app needs access to speech recognition to convert your voice to text."

### ConvexManager Pattern
- MainActor-isolated for UI updates
- Async/await API for clean error handling
- Temporary M1 session synthesis (will be replaced with SessionManager in M3)
- Multiple response format handling for robust Convex communication

### Error Handling Strategy
- ConvexError enum with localized descriptions
- Graceful fallbacks for network issues
- UI feedback for connection status and submission results

## Testing & Verification

### M1 Verification Checklist
- [ ] Build succeeds without warnings
- [ ] Tap mic, speak, stop - transcription appears
- [ ] thoughtId printed in console after submission
- [ ] getProcessedThoughts returns submitted thought with AI analysis
- [ ] Hawaiian zone classification displayed (Mauka/Kula/Makai/Kapu)
- [ ] Todo detection results shown when applicable
- [ ] UI shows success/error status appropriately

### Common Issues
- Ensure Config.convexDeploymentURL is set to `https://flexible-cat-284.convex.cloud`
- Check microphone and speech recognition permissions in iOS Settings
- Verify Convex functions are deployed and accessible at flexible-cat-284 deployment
- Audio session configuration may need adjustment for different iOS versions
- Ensure function calls use `thoughtsCore.addThought` and `thoughtsCore.getProcessed` endpoints

### Integration with HuiHui Test Suite
The iOS app now integrates with the same Convex deployment as the Expo app, enabling:
- Real-time visualization of spoken thoughts on desktop apps (ports 3001-3004)
- Shared session data across mobile and desktop interfaces
- AI processing pipeline with Hawaiian zone classification and todo detection

## Branch Strategy
- Current branch: `feat/m1-stt-convex`
- Main branch: `main`
- Feature branches follow: `feat/m[milestone]-[description]`
- Tags follow: `v0.[milestone].0-m[milestone]`