# dSYM Upload Issue Overview (PvPorcupine.framework)

## Summary
App Store upload fails because the archive does **not** include a dSYM for `PvPorcupine.framework` with UUID:
`55F9224B-98BD-391A-B611-446FA16E8DA6`.

This is a closed‑source XCFramework from Picovoice (Porcupine). Xcode cannot generate a dSYM if the vendor stripped symbols and did not ship a dSYM. The missing dSYM is therefore a **vendor‑side artifact gap**.

---

## What we verified

### 1) The Porcupine XCFramework ships without dSYMs
Checked:
`Pods/Porcupine-iOS/lib/ios/PvPorcupine.xcframework`

Contents (no dSYM bundles present):
- `Info.plist`
- `ios-arm64`
- `ios-arm64_x86_64-simulator`

### 2) CocoaPods latest version does not fix it
- CocoaPods latest available: **Porcupine-iOS 3.0.4**
- We upgraded from **3.0.0 → 3.0.4** and reinstalled pods.
- The XCFramework still does **not** include dSYMs.
- App Store upload error persists.

### 3) New wake-word model file provided
User has:
`Hui-Hui_en_ios_v4_0_0.ppn`

This likely requires **Porcupine v4**, but CocoaPods does not publish v4 at this time.

---

## Error Seen on Upload
> "The archive did not include a dSYM for the PvPorcupine.framework with the UUIDs [55F9224B-98BD-391A-B611-446FA16E8DA6]. Ensure that the archive's dSYM folder includes a DWARF file for PvPorcupine.framework with the expected UUIDs."

---

## Root Cause (Most Likely)
Picovoice’s distributed XCFramework (Porcupine) is **stripped** and does not provide a matching dSYM. Since it’s a binary dependency, Xcode cannot recreate that dSYM.

---

## Paths Forward

### Option A — Ask Picovoice for the missing dSYM
Provide:
- The UUID: `55F9224B-98BD-391A-B611-446FA16E8DA6`
- The exact version: `Porcupine-iOS 3.0.4` (or 3.0.0, if using that build)

If they supply a matching dSYM:
- Upload via Xcode Organizer → Archive → **Upload dSYMs**.

### Option B — Use a Porcupine v4 SDK
Since you have `Hui-Hui_en_ios_v4_0_0.ppn`, you likely need Porcupine **v4**. This is not on CocoaPods yet.

Possible approach:
- Pull Picovoice SDK directly from GitHub with a specific **v4 tag/commit** and update Podfile to use that source.
- Confirm the v4 XCFramework includes dSYMs.

### Option C — Stay on 3.x with matching .ppn
If you must stay on CocoaPods 3.x:
- Use a **3.x compatible** `.ppn` file.
- Still need dSYM from Picovoice or acceptance without it (not possible for App Store validation).

---

## What Was Tried (and Failed)
- Upgraded Pod to `Porcupine-iOS 3.0.4`.
- Inspected XCFramework for `.dSYM` bundles → **none** present.

---

## Key Files / Locations
- Podfile: `Podfile`
- Porcupine XCFramework: `Pods/Porcupine-iOS/lib/ios/PvPorcupine.xcframework`
- Current wake word model(s):
  - `Hui-Hui_en_ios_v3_0_0.ppn`
  - `Hui-Hui_en_ios_v4_0_0.ppn`

---

## Recommendation
Contact Picovoice support for the missing dSYM, or obtain a v4 SDK from them (if you want to use the v4 `.ppn`).

This issue cannot be fully resolved from the app side without vendor-provided symbols.
