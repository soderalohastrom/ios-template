# Mobile STT Enhancement Documentation

## Overview
This document details the enhanced mobile Speech-to-Text implementation for HuiHui iOS app, focusing on comprehensive context collection for improved STT processing and user experience.

## Architecture Overview

### Core Components
1. **MobileContextCollector**: Centralized context gathering service
2. **Enhanced SessionContext**: Comprehensive mobile device state
3. **Activity Mode Selection**: User-driven contextual labels
4. **Privacy-First Design**: App Store compliant data collection

## Implementation Details

### MobileContextCollector.swift
Responsible for gathering comprehensive device context:

#### Location Services
- **Permission**: NSLocationWhenInUseUsageDescription (optional)
- **Accuracy**: kCLLocationAccuracyHundredMeters (privacy-balanced)
- **Distance Filter**: 100m (reduces unnecessary updates)
- **Usage**: Activity context correlation (home vs. commute patterns)

#### Network Monitoring
- **Framework**: Network.framework (NWPathMonitor)
- **Detection**: WiFi, Cellular, Offline states
- **Purpose**: Upload strategy optimization and processing hints

#### Audio Quality Metrics
- **Real-time Audio Level**: Input volume monitoring (-160dB to 0dB)
- **Background Noise Floor**: Exponential moving average for noise estimation  
- **Recording Duration**: Precise timing for processing optimization
- **Interruption Counting**: Call/notification disruption tracking

#### Device Context
- **Battery Level**: Power-aware processing decisions
- **Audio Input Source**: Built-in mic, AirPods, Bluetooth, wired detection
- **Device Info**: Model and iOS version for compatibility

### Session Management

#### 30-Minute Window Strategy
```swift
let thirtyMinuteInterval = 30 * 60.0
let sessionWindow = floor(currentTime / thirtyMinuteInterval)
let sessionId = "session-\(Int(sessionWindow))"
```

**Benefits:**
- **Natural Boundaries**: Aligns with typical thought/activity patterns
- **Processing Optimization**: Server can optimize for temporal clusters
- **Privacy Control**: Clear data retention boundaries
- **Scalability**: Predictable session sizes for processing

#### Activity Mode Context
Six contextual modes for STT optimization:

| Mode | Color | Subtitle | STT Hint |
|------|-------|----------|----------|
| Awaken | Orange | - | General morning processing |
| Shower | Blue | "heavy noise ✗" | Maximum noise suppression |
| Commute | Purple | "light noise ✗" | Medium noise filtering |
| Walk/Workout | Green | "slight voice 🎯" | Voice isolation focus |
| Tea/Martini | Red | "more voice 🎯" | Enhanced speech clarity |
| Goodnight | Indigo | - | Evening context |

## Privacy & App Store Compliance

### Data Justification Matrix
| Field | Purpose | App Store Risk | Mitigation |
|-------|---------|---------------|-----------|
| `batteryLevel` | Power-aware processing | Low | Technical optimization |
| `networkType` | Upload strategy | Low | Connection management |
| `audioInputSource` | STT algorithm selection | Low | Audio processing |
| `speechConfidence` | Quality metrics | None | STT feedback |
| `coordinates` | Context correlation | Medium | Optional, clear purpose |
| `audioLevel` | Quality assessment | Low | Technical data only |
| `backgroundNoiseLevel` | Noise suppression | Low | Audio processing |
| `recordingDuration` | Performance metrics | None | Technical timing |
| `interruptions` | Quality assessment | Low | Error tracking |

### Privacy-First Principles
1. **Optional Location**: Core functionality works without GPS
2. **When-In-Use Only**: No background location tracking
3. **Clear Descriptions**: Transparent Info.plist permissions
4. **Technical Focus**: All data serves STT optimization
5. **No Content Leakage**: Audio metrics don't reveal speech content

## Integration Points

### Convex Schema Compatibility
The enhanced `SessionContext` maintains backward compatibility while adding:
- Mobile device metrics
- Location context (optional)
- Audio quality indicators
- Activity mode selection

### ConvexManager API
Two methods available:
```swift
// Legacy API (backwards compatible)
func addThought(with content: String, activity: String?, ...) async throws -> String

// Enhanced API (new)
func addThoughtWithContext(content: String, sessionContext: SessionContext, ...) async throws -> String
```

## Performance Considerations

### Battery Impact
- **Network Monitoring**: Minimal overhead using NWPathMonitor
- **Location Services**: Conservative accuracy settings (100m, 100m distance filter)
- **Audio Processing**: Lightweight level calculations during existing recording

### Memory Footprint
- **Single Instance**: MobileContextCollector lifecycle managed by view controller
- **Lazy Loading**: Framework imports only when needed
- **Automatic Cleanup**: Proper deinit and notification removal

## Testing Strategy

### Unit Tests
- [ ] Context collection accuracy
- [ ] Session ID generation consistency
- [ ] Privacy permission handling
- [ ] Network state detection

### Integration Tests
- [ ] Convex API with enhanced context
- [ ] Activity mode state management
- [ ] Location permission flows
- [ ] Audio quality metrics accuracy

### Privacy Testing
- [ ] Location denied scenarios
- [ ] Background behavior verification
- [ ] Data transmission validation
- [ ] Permission prompt flows

## Future Enhancements

### Planned M2+ Features
- **Movement Detection**: CoreMotion integration for walking/driving states
- **Ambient Sound Classification**: Audio environment classification
- **Smart Session Boundaries**: ML-driven session detection
- **Offline Context Caching**: Local context storage for poor connectivity

### Considerations for Later
- **Biometric Context**: Heart rate, stress indicators (if user consents)
- **Calendar Integration**: Meeting context awareness
- **Weather Correlation**: Environmental context
- **App Usage Patterns**: User behavior insights

## Documentation Updates Required

### For Developers
- Update API documentation with new fields
- Add privacy policy sections for new data
- Document activity mode customization options

### For App Store
- Update App Store description emphasizing STT optimization
- Prepare privacy nutrition label updates
- Document data usage in privacy policy
- Prepare reviewer notes explaining STT enhancement rationale

## Migration Notes

### Backwards Compatibility
- Existing clients using legacy API continue to work
- New fields are optional in schema
- Gradual rollout possible through feature flags

### Deployment Strategy
1. **Phase 1**: Deploy enhanced schema (backwards compatible)
2. **Phase 2**: Enable mobile context collection
3. **Phase 3**: Activate server-side processing optimizations
4. **Phase 4**: Deprecate legacy API (future)

---

*This enhancement represents a balanced approach to mobile STT optimization, prioritizing user privacy while enabling sophisticated context-aware processing.*