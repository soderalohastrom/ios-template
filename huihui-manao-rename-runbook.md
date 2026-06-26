# Runbook — Promote & Rename: SimpleIOSApp → HuiHui Manaʻo

> **Run this on Roman (macOS) via Claude Code or terminal.** A web chat can't touch the local FS.
> **Golden rule:** the bundle identifier NEVER changes. Everything else is cosmetic.
> Commit (or branch) before each phase so any step is reversible.

## Names (decided)

| Thing | Old | New |
|---|---|---|
| PROJECTS folder | `kahe-wai-mana-o/voice_ios_template/` | `huihui-manao/` (PROJECTS root) |
| Xcode project | `SimpleIOSApp.xcodeproj` | `HuiHuiManao.xcodeproj` |
| Target / Scheme / `PRODUCT_NAME` | `SimpleIOSApp` | `HuiHuiManao` |
| Source folder/group | `SimpleIOSApp/` | `HuiHuiManao/` |
| `CFBundleDisplayName` | (whatever) | `HuiHui Manaʻo`  (proper ʻokina U+02BB) |
| `PRODUCT_BUNDLE_IDENTIFIER` | (current) | **UNCHANGED — freeze it** |

Internal name is ASCII `HuiHuiManao` (no space, no ʻokina). The ʻokina lives ONLY in the display name.

---

## Phase 0 — Verify identity (do NOT skip)

```bash
cd ~/PROJECTS/kahe-wai-mana-o/voice_ios_template
xcodebuild -showBuildSettings -project SimpleIOSApp.xcodeproj 2>/dev/null \
  | grep -iE 'PRODUCT_BUNDLE_IDENTIFIER|PRODUCT_NAME|DISPLAY_NAME|DEVELOPMENT_TEAM'
```

- Record `PRODUCT_BUNDLE_IDENTIFIER`  → call it `$FROZEN_BUNDLE_ID`.
- In App Store Connect → **HuiHui Manaʻo** → App Information → **Bundle ID**.
- **If they match → proceed. If not → STOP**, this isn't the same app; figure out which folder is before renaming.

## Phase 1 — Safety net

```bash
cd ~/PROJECTS/kahe-wai-mana-o            # repo root (confirm: git -C . rev-parse --show-toplevel)
git status                               # working tree must be clean
git add -A && git commit -m "checkpoint: pre-rename SimpleIOSApp"
git tag pre-huihui-rename                # one-command rollback point
```

Confirm the repo boundary and contents before flattening:

```bash
git rev-parse --show-toplevel            # is kahe-wai-mana-o the repo root?
ls -la ~/PROJECTS/kahe-wai-mana-o        # anything besides voice_ios_template/? (docs, assets, siblings)
```

- If the folder holds ONLY the app → flatten is safe (Phase 4).
- If it holds other things → decide what comes along vs stays; adjust Phase 4.

## Phase 2 — Rename inside Xcode (let Xcode do the pbxproj surgery)

1. Open `SimpleIOSApp.xcodeproj` in Xcode.
2. In the Project Navigator, slow-click the **project root** ("SimpleIOSApp") → type `HuiHuiManao`.
3. Xcode shows a **"Rename project content items?"** sheet → review the checklist → **Rename**.
   This renames the target, scheme, product, and most internal references.
4. Verify `PRODUCT_BUNDLE_IDENTIFIER` is still `$FROZEN_BUNDLE_ID` (Target → Signing & Capabilities).
   **If Xcode changed it, set it back.**
5. Set the display name: Target → General → **Display Name** = `HuiHui Manaʻo`
   (or build settings `INFOPLIST_KEY_CFBundleDisplayName = HuiHui Manaʻo` if using generated Info.plist).
6. Product → Clean Build Folder → **Build**. Must compile.

```bash
# commit the Xcode-side rename
git add -A && git commit -m "rename: SimpleIOSApp target/scheme/product -> HuiHuiManao (bundle ID frozen)"
```

> Note: Xcode renames the *group* but sometimes not the on-disk source folder. Check the folder's
> path in the File Inspector; if it still says `SimpleIOSApp/`, rename on disk in Phase 4 and fix the path.

## Phase 3 — Rename the .xcodeproj file (if Xcode didn't)

```bash
cd ~/PROJECTS/kahe-wai-mana-o/voice_ios_template
[ -d SimpleIOSApp.xcodeproj ] && git mv SimpleIOSApp.xcodeproj HuiHuiManao.xcodeproj
# rename the on-disk source folder if still old:
[ -d SimpleIOSApp ] && git mv SimpleIOSApp HuiHuiManao
```

Reopen `HuiHuiManao.xcodeproj`, confirm no **red (missing) file references** in the navigator, Build again.

```bash
git add -A && git commit -m "rename: .xcodeproj and source folder -> HuiHuiManao"
```

## Phase 4 — Promote to PROJECTS root + flatten

Pick the branch that matches Phase 1's findings.

**Branch A — `kahe-wai-mana-o` wraps only this app (rename the repo, flatten one level):**
```bash
cd ~/PROJECTS
git -C kahe-wai-mana-o mv voice_ios_template/* kahe-wai-mana-o/ 2>/dev/null || true
# move dotfiles too (gitignore etc.) — review first:
shopt -s dotglob; git -C kahe-wai-mana-o mv voice_ios_template/* kahe-wai-mana-o/ 2>/dev/null; shopt -u dotglob
rmdir kahe-wai-mana-o/voice_ios_template 2>/dev/null
git -C kahe-wai-mana-o add -A && git -C kahe-wai-mana-o commit -m "flatten: lift app to repo root"
mv kahe-wai-mana-o huihui-manao          # rename repo folder; .git history preserved
```

**Branch B — keep the app as its own repo at root (cleaner separation):**
```bash
cd ~/PROJECTS
cp -R kahe-wai-mana-o/voice_ios_template huihui-manao
cd huihui-manao
rm -rf .git && git init && git add -A && git commit -m "init: HuiHui Manaʻo native iOS app"
# (history stays in the old repo as archive; or git filter-repo to carry just this subtree)
```

> Branch A preserves history with the least effort and is usually right for a single-app wrapper.
> Branch B if you want a clean repo and don't need this app's commit history inline.

Open `~/PROJECTS/huihui-manao/HuiHuiManao.xcodeproj`. If file references went red after the depth change,
fix them (they're relative to the .xcodeproj — moving the project as a unit is fine; flattening can shift
relative paths to anything *outside* the project folder). Clean → Build.

## Phase 5 — Confirm TestFlight continuity (the real proof)

```bash
cd ~/PROJECTS/huihui-manao
xcodebuild -scheme HuiHuiManao -showBuildSettings 2>/dev/null \
  | grep -iE 'PRODUCT_BUNDLE_IDENTIFIER|PRODUCT_NAME|DISPLAY_NAME'
```

- `PRODUCT_BUNDLE_IDENTIFIER` == `$FROZEN_BUNDLE_ID`  ✅
- `PRODUCT_NAME` == `HuiHuiManao`  ✅
- Display name == `HuiHui Manaʻo`  ✅

Then **Archive → Distribute → TestFlight (internal)**. If it uploads to the existing **HuiHui Manaʻo**
record (same bundle ID) as a new build — identity preserved, rename clean. Done.

## Rollback

```bash
git reset --hard pre-huihui-rename
# if the repo folder was already renamed: mv huihui-manao kahe-wai-mana-o first
```

---

## Gotchas

- **Bundle ID drift is the silent killer.** Re-check it after the Xcode rename sheet AND after archive.
- **ʻokina only in display name.** Never in target/scheme/product/folder/bundle-id.
- **CocoaPods?** If a `Podfile`/`.xcworkspace` exists, the workspace references the old project name and
  the Podfile may name the target `SimpleIOSApp` → update both, then `pod install`, and open the
  `.xcworkspace` (not the `.xcodeproj`) going forward.
- **Schemes in source control:** confirm `HuiHuiManao.xcscheme` exists under
  `*.xcodeproj/xcshareddata/xcschemes/` and the old `SimpleIOSApp.xcscheme` is gone.
- **Derived data:** if you hit phantom build errors, delete
  `~/Library/Developer/Xcode/DerivedData/SimpleIOSApp-*` and `HuiHuiManao-*` and rebuild.
- **Fastlane / CI / EAS / scripts** referencing `SimpleIOSApp` or the old path → grep and update:
  `grep -rIl --exclude-dir=.git -e SimpleIOSApp -e voice_ios_template ~/PROJECTS/huihui-manao`
