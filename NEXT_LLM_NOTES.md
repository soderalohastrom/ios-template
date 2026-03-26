# Project Notes for Next LLM

## What was done to modernize + merge features

### 1) Consolidated AppGroupManager into a single source file
- There were two `AppGroupManager.swift` files:
  - `SimpleIOSApp/SimpleIOSApp/AppGroupManager.swift`
  - `SimpleIOSApp/AppGroupManager.swift`
- The features were merged into **one** file in the main app target:
  - `SimpleIOSApp/SimpleIOSApp/AppGroupManager.swift`
- The duplicate root file was removed to avoid conflicts.

### 2) AppGroupManager now includes all shared features
- App Group handling with Info.plist override and fallback:
  - Reads `AppGroupIdentifier` from `Info.plist` if present
  - Falls back to `group.com.paumalu.huiHuiBoard`
  - Falls back to `.standard` if app group defaults fail
- Convex config sharing:
  - `shareConvexConfig(deploymentURL:accessKey:)`
  - `getConvexConfig()`
- Shared URL storage + metadata:
  - `storeSharedURL(_:metadata:)`
  - `getLastSharedURL()`
  - `clearLastSharedURL()`
- Notification helpers:
  - `Notification.Name.urlShared`
  - `Notification.Name.urlProcessed`
- `URLMetadata` struct with optional `UIImage` thumbnail (UIKit imported).

### 3) Fix for missing AppGroupManager scope
- `ViewController.swift` references `AppGroupManager.shareConvexConfig(...)`.
- This is now resolved by the merged `SimpleIOSApp/SimpleIOSApp/AppGroupManager.swift`.

### 4) CocoaPods toolchain search path warnings
- Some pod targets emitted warnings like:
  - `Search path '/var/run/com.apple.security.cryptexd/.../Metal.xctoolchain/usr/lib/swift/iphonesimulator' not found`
- Added this line to affected pod xcconfig files to force a valid toolchain:
  - `TOOLCHAIN_DIR = $(DEVELOPER_DIR)/Toolchains/XcodeDefault.xctoolchain`
- Updated files:
  - `Pods/Targets Support Files/Pods-SimpleIOSApp/Pods-SimpleIOSApp.debug.xcconfig`
  - `Pods/Targets Support Files/Pods-SimpleIOSApp/Pods-SimpleIOSApp.release.xcconfig`
  - `Pods/Pods/ios-voice-processor/Support Files/ios-voice-processor.debug.xcconfig`
  - `Pods/Pods/ios-voice-processor/Support Files/ios-voice-processor.release.xcconfig`
  - `Pods/Pods/Porcupine-iOS/Support Files/Porcupine-iOS.debug.xcconfig`
  - `Pods/Pods/Porcupine-iOS/Support Files/Porcupine-iOS.release.xcconfig`

## Files changed / created / removed
- Updated: `SimpleIOSApp/SimpleIOSApp/AppGroupManager.swift`
- Removed: `SimpleIOSApp/AppGroupManager.swift`
- Updated: pod xcconfigs listed above
- Added: this note file (`NEXT_LLM_NOTES.md`)

## Follow-up suggestions
- If using an App Group for share extension, add `AppGroupIdentifier` to `SimpleIOSApp/SimpleIOSApp/Info.plist`.
- If you run `pod install`, the xcconfig edits may be overwritten; reapply if warnings return.
