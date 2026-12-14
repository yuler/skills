---
name: apple-app-screenshots
description: Build, install, launch, navigate, and capture real Apple app screenshots across iPhone (Dynamic Island), iPad, Apple Watch, and foldable/new-form-factor iPhones (Air/Duo/Fold) via Xcode Simulator (primary) or physical devices. Use when capturing real UI screenshots of an iOS/iPadOS/watchOS app for local review, documentation, multi-locale checks, or App Store raw frames.
---

# apple-app-screenshots

Capture real, reproducible screenshots of an Apple app (iPhone, iPad, Apple Watch, iPhone Air / Duo / Fold) directly from a built binary, with clean `9:41` status bars, multi-locale and light/dark switching, and predictable local output.

## Principles

- **Dynamic discovery only**: Never hardcode host home directories, Xcode `.app` paths, or pinned device model names into project docs. Discover `simctl` and available simulators at runtime.
- **Keep repos clean**: Default output goes to `./tmp/<app>-screenshots/<device>/<locale>/`. Check that `tmp/` is in `.gitignore` before writing; only write to tracked paths (such as `shots/`) when the user explicitly requests `--out`.
- **Clean frames by default**: Capture lossless PNG (`--mode raw`) with a normalized `9:41` full-signal status bar. Switch to `--format jpeg`, `--mode masked`, or `--mode framed` (device bezel + Dynamic Island) when needed.
- **Avoid simulator contention**: If CI or another build is actively using a booted simulator on the same Mac, target a different available UDID.

## Workflow

Copy and track progress:

```
Apple app screenshots:
- [ ] 1. Inspect project build setup, bundle ID, and any declared screen routes
- [ ] 2. Resolve and boot target simulator(s) via scripts/sim-device.sh
- [ ] 3. Build and install the app onto each target simulator
- [ ] 4. Prepare app state, locale, appearance, and navigate to target screen(s)
- [ ] 5. Capture screenshots via scripts/sim-capture.sh and verify images
- [ ] 6. Report saved paths (and clean up status bar overrides if requested)
```

---

### Step 1: Discover Project Setup & Screen Routes

Auto-detect the project's build entry point before asking the user:

1. **Project / workspace**:
   - Check for `*.xcworkspace` (CocoaPods / multi-project) or `*.xcodeproj` (often under repo root or `ios/`).
   - If `project.yml` (XcodeGen) exists and `.xcodeproj` is missing, generate it first (e.g., `xcodegen generate` or the repo's `mise run ios:gen` / `./scripts/*xcodegen*.sh`).
   - Check `AGENTS.md`, `README.md`, or `docs/` for project-specific hints: scheme name, bundle ID, onboarding skip keys, launch arguments, deep links, or screen checklists.
2. **Schemes & Bundle ID**:
   ```bash
   xcodebuild -list -project <path>.xcodeproj   # or -workspace <path>.xcworkspace
   xcodebuild -project <path>.xcodeproj -scheme <Scheme> -showBuildSettings \
     | awk -F' = ' '/PRODUCT_BUNDLE_IDENTIFIER/ {print $2; exit}'
   ```
3. **Output directory hygiene**:
   - Default output root: `./tmp/<app-slug>-screenshots/<device>/<locale>/`
   - Verify `tmp/` is ignored (`git check-ignore -q tmp || echo "Warning: tmp/ is not gitignored"`). If the user passed an explicit target directory (e.g., `shots/`), use that instead.

---

### Step 2: Select & Boot Target Device(s)

Use the bundled `scripts/sim-device.sh` helper to inspect and resolve simulators by preset, name substring, or UDID:

```bash
# List preset defaults (iphone, ipad, watch, duo, air) and all available simulators
scripts/sim-device.sh list

# Resolve a preset or explicit name to UDID (or JSON with --json)
SIM_ID="$(scripts/sim-device.sh resolve iphone)"
scripts/sim-device.sh resolve ipad --json

# Boot and wait until ready
SIM_ID="$(scripts/sim-device.sh boot iphone)"
```

Preset matching rules:

| Preset        | Selection Priority                                                                              |
| ------------- | ----------------------------------------------------------------------------------------------- |
| `iphone`      | Newest iOS runtime + Dynamic Island iPhone (`Pro Max` > `Pro` > base 15+); skips SE / 16e       |
| `ipad`        | Newest iOS runtime + `iPad Pro 13-inch` > `12.9-inch` > `11-inch` > `iPad Air 13-inch`          |
| `watch`       | Newest watchOS runtime + `Apple Watch Ultra` > `Series` (largest mm); hints if runtime missing  |
| `duo`, `fold` | Foldable / dual-screen iPhone (`Duo` / `Fold` / `Flip`) when shipped in the active Xcode        |
| `air`         | Newest `iPhone Air`                                                                             |
| `booted`      | Currently booted simulator (prefers iPhone if multiple are booted)                              |
| `<name\|udid>` | Exact or case-insensitive substring match on simulator name, or explicit UDID                   |

> [!NOTE]
> If `watch` fails because watchOS Simulator runtime is not installed, run `xcodebuild -downloadPlatform watchOS` (see `reference.md`). For physical devices via `devicectl`, see `reference.md`.

---

### Step 3: Build & Install the App

Build for the resolved simulator UDID using an isolated derived data path under `./tmp/` (or `/tmp/`):

```bash
DERIVED="./tmp/ios-screenshot-build"

# For .xcodeproj (swap -project for -workspace if using a workspace)
xcodebuild \
  -project ios/MyApp.xcodeproj \
  -scheme MyApp \
  -configuration Debug \
  -destination "platform=iOS Simulator,id=${SIM_ID}" \
  -derivedDataPath "${DERIVED}" \
  build

APP_PATH="${DERIVED}/Build/Products/Debug-iphonesimulator/MyApp.app"
xcrun simctl install "${SIM_ID}" "${APP_PATH}"
```

- For **watchOS**, use `-destination "platform=watchOS Simulator,id=${SIM_ID}"` and `Debug-watchsimulator/<WatchApp>.app`.
- Prefer normal `Debug` signing so App Groups, Keychain, and local mock fixtures work reliably.

---

### Step 4: Prepare State, Locale, Appearance & Navigate

Use the highest-automation tier supported by the project:

#### Tier 1 — Automated Route Entry (Preferred when available)
- **Launch arguments**: Pass app-defined flags on `simctl launch`, e.g.:
  ```bash
  xcrun simctl terminate "${SIM_ID}" "${BUNDLE_ID}" 2>/dev/null || true
  xcrun simctl launch "${SIM_ID}" "${BUNDLE_ID}" \
    -AppleLanguages "(en)" -AppleLocale en_US \
    --skip-onboarding --screen home
  ```
- **Deep links**: Navigate after launch via `xcrun simctl openurl "${SIM_ID}" "myapp://route"`.
- **XCUITest snapshot target**: If the project includes a UI test target that captures screenshots, run `xcodebuild test` against `-destination "platform=iOS Simulator,id=${SIM_ID}"`.

#### Tier 2 — State & Permission Seeding
- **Skip onboarding / set flags in `UserDefaults`**:
  ```bash
  CONTAINER="$(xcrun simctl get_app_container "${SIM_ID}" "${BUNDLE_ID}" data)"
  PLIST="${CONTAINER}/Library/Preferences/${BUNDLE_ID}.plist"
  /usr/libexec/PlistBuddy -c "Add :<key> bool true" "${PLIST}" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Set :<key> true" "${PLIST}"
  ```
- **Pre-grant permissions** (avoid blocking system alerts):
  ```bash
  xcrun simctl privacy "${SIM_ID}" grant photos "${BUNDLE_ID}"
  ```
- **Seed media** (for photo/media apps):
  ```bash
  xcrun simctl addmedia "${SIM_ID}" path/to/sample.jpg
  ```

#### Tier 3 — Interactive Navigation
- When a screen requires multi-step UI interaction without deep links or launch args, bring Simulator forward (`open -a Simulator --args -CurrentDeviceUDID "${SIM_ID}"`), navigate to the target state (or pause for the user to tap), then run `scripts/sim-capture.sh`.

Wait `2–4s` after launch (or use `--delay 3` in `sim-capture.sh`) so launch splashes and entry animations finish settling.

---

### Step 5: Capture & Export Screenshots

Run `scripts/sim-capture.sh` for each target screen:

```bash
# Default: clean 9:41 status bar, raw unmasked PNG
scripts/sim-capture.sh \
  --device "${SIM_ID}" \
  --out "./tmp/${APP_SLUG}-screenshots/iphone/en/01-home.png"

# Dark mode + JPEG output
scripts/sim-capture.sh \
  --device "${SIM_ID}" \
  --appearance dark \
  --format jpeg --quality 90 \
  --out "./tmp/${APP_SLUG}-screenshots/iphone/en/01-home-dark.jpg"

# Display mask (transparent rounded corners + Dynamic Island cutout on PNG)
scripts/sim-capture.sh \
  --device "${SIM_ID}" \
  --mode masked \
  --out "./tmp/${APP_SLUG}-screenshots/iphone/en/01-home-masked.png"

# Framed device bezel + Dynamic Island (captures visible Simulator.app window)
scripts/sim-capture.sh \
  --device "${SIM_ID}" \
  --mode framed \
  --out "./tmp/${APP_SLUG}-screenshots/iphone/en/01-home-framed.png"
```

#### Capture Mode Guide

| `--mode` | Behavior                                                                 | Best For                                       |
| -------- | ------------------------------------------------------------------------ | ---------------------------------------------- |
| `raw`    | Unmasked rectangular framebuffer (`simctl io screenshot --mask=ignored`) | App Store uploads, ASO frame templates, diffs  |
| `masked` | Display cutout mask (`--mask=alpha` for PNG, `--mask=black` for JPEG)    | Docs / slides showing rounded corners & island |
| `framed` | Captures Simulator.app window (`screencapture -l <wid> -o -x`)           | Presentation shots with full bezel & island    |

#### Multi-Locale & Appearance Matrix
- Relaunch the app with `-AppleLanguages "(<locale>)" -AppleLocale <locale>` for each locale (`en`, `zh-Hans`, `ja`, etc.).
- Pass `--appearance light` / `--appearance dark` to `scripts/sim-capture.sh` when shooting both themes, writing to `./tmp/<app>-screenshots/<device>/<locale>/` (or `<locale>-dark/`).
- See `reference.md` for a full multi-device × multi-locale batch loop.

---

### Step 6: Verify & Report

1. Inspect each captured image (visually via file read / preview) to confirm:
   - Not stuck on a launch splash, permission alert, or onboarding screen.
   - Correct locale, appearance, and `9:41` status bar.
   - Expected pixel dimensions for the target device.
2. Report the output directory and clickable file paths to the user.
3. Optional cleanup: run `xcrun simctl status_bar "${SIM_ID}" clear` if you want to restore the simulator's live clock/battery afterward.

## Reference

See [reference.md](./reference.md) for:
- Multi-device × multi-locale batch capture recipes
- Physical device (`xcrun devicectl`) install, launch, and screenshot notes
- Apple Watch runtime installation and companion pairing
- Optional project-level screenshot manifest convention
- Troubleshooting (Screen Recording permission for `--mode framed`, missing runtimes, Simulator window bezels)
