# apple-app-screenshots Reference

Detailed recipes, physical device notes, Apple Watch setup, and troubleshooting for `apple-app-screenshots`.

---

## 1. Multi-Device × Multi-Locale Batch Loop

```bash
APP_SLUG="myapp"
BUNDLE_ID="com.example.myapp"
OUT_ROOT="./tmp/${APP_SLUG}-screenshots"
DEVICES=("iphone" "ipad")
LOCALES=("en" "zh-Hans" "ja")
APPEARANCES=("light")

for dev in "${DEVICES[@]}"; do
  SIM_ID="$(scripts/sim-device.sh boot "$dev")"
  # Build & install once per device (or reuse build products across same-platform simulators)
  for locale in "${LOCALES[@]}"; do
    for theme in "${APPEARANCES[@]}"; do
      xcrun simctl terminate "$SIM_ID" "$BUNDLE_ID" 2>/dev/null || true
      xcrun simctl launch "$SIM_ID" "$BUNDLE_ID" \
        -AppleLanguages "(${locale})" \
        -AppleLocale "${locale}"
      sleep 3

      scripts/sim-capture.sh \
        --device "$SIM_ID" \
        --appearance "$theme" \
        --out "${OUT_ROOT}/${dev}/${locale}/01-home.png"
    done
  done
done
```

> Tip: For `zh-Hans`, `en`, `ja`, `-AppleLanguages "(zh-Hans)" -AppleLocale zh_Hans` applies per-process without rebooting the Simulator.

---

## 2. Physical Devices (`xcrun devicectl`)

Use physical devices only when a feature cannot run on Simulator (e.g., real camera/LiDAR, NFC, TrueDepth, hardware haptics, or device-only App Store verification).

```bash
# 1. List paired physical devices
xcrun devicectl list devices

# 2. Build for generic/specific iOS device
xcodebuild \
  -project ios/MyApp.xcodeproj \
  -scheme MyApp \
  -configuration Debug \
  -destination "platform=iOS,id=<DEVICE_UDID>" \
  -derivedDataPath ./tmp/ios-device-build \
  -allowProvisioningUpdates \
  build

# 3. Install and launch via devicectl
xcrun devicectl device install app \
  --device <DEVICE_UDID> \
  ./tmp/ios-device-build/Build/Products/Debug-iphoneos/MyApp.app

xcrun devicectl device process launch \
  --device <DEVICE_UDID> \
  com.example.myapp
```

### Capturing Screenshots from a Physical Device

`xcrun devicectl` does **not** include a `screenshot` subcommand. Use one of:
1. **Xcode Devices & Simulators** (`Window → Devices and Simulators` / `⇧⌘2` → select device → **Take Screenshot**). Saves a PNG to `~/Desktop` (move it into `./tmp/<app>-screenshots/device/`).
2. **`pymobiledevice3`** (if installed):
   ```bash
   pymobiledevice3 developer dvt screenshot ./tmp/myapp-screenshots/device/01-home.png
   ```
3. **Device hardware buttons** + AirDrop / Image Capture.

---

## 3. Apple Watch Simulators & Companion Pairing

### Missing watchOS Runtime
If `scripts/sim-device.sh resolve watch` reports no available watch simulators:

```bash
# Check installed runtimes
xcrun simctl list runtimes

# Download watchOS simulator runtime via Xcode
xcodebuild -downloadPlatform watchOS
```

### Pairing a Watch Simulator with an iPhone Simulator
When a Watch app depends on `WatchConnectivity` or an iOS companion app:

```bash
PHONE_ID="$(scripts/sim-device.sh boot iphone)"
WATCH_ID="$(scripts/sim-device.sh boot watch)"
xcrun simctl list pairs
xcrun simctl pair "$WATCH_ID" "$PHONE_ID"
```

### watchOS Build & Capture Notes
- Build destination: `-destination "platform=watchOS Simulator,id=${WATCH_ID}"`.
- Product path: `Debug-watchsimulator/<WatchApp>.app`.
- `scripts/sim-capture.sh` automatically limits `simctl status_bar override` on `watchOS` to `--time 9:41 --batteryState charged --batteryLevel 100` (skipping cellular/Wi-Fi flags unsupported on watchOS).

---

## 4. Dynamic Island, iPhone Air & Foldable / Duo Form Factors

- **`iphone` preset**: Automatically avoids non-Dynamic-Island legacy/notch models (`iPhone SE`, `iPhone 16e`, `iPhone 13`, `iPhone 14` non-Pro) and prefers the newest `Pro Max` / `Pro` simulator available on the host.
- **`air` preset**: Matches `iPhone Air` directly.
- **`duo` / `fold` preset**: Matches any future foldable / dual-screen iPhone device type shipped by Xcode (`Duo`, `Fold`, `Flip`). If the installed Xcode does not include one yet, `sim-device.sh` exits with a clear message listing the newest iPhone models installed on the machine.
- **Explicit override**: Pass any exact name or substring (e.g., `--device "iPhone 17 Pro"` or `--device "iPad mini"`) or a full UDID.

---

## 5. Optional Project-Level Screenshot Manifest Convention

Projects that want zero-guesswork screenshots across agents can document a short section in `AGENTS.md` or `docs/screenshots.md`:

```markdown
## Screenshots
- Project: `ios/MyApp.xcodeproj` (generate with `mise run ios:gen` if missing)
- Scheme: `MyApp`
- Bundle ID: `com.example.myapp`
- Skip onboarding plist key: `myapp.hasCompletedOnboarding = true`
- Permissions needed: `photos`
- Default devices: `iphone`, `ipad`
- Locales: `en`, `zh-Hans`, `ja`
- Screens:
  1. `01-home` — default landing after onboarding skipped
  2. `02-detail` — launch with `--screen detail` (or `myapp://detail/demo`)
  3. `03-paywall` — launch with `--screen paywall`
```

When present, follow the project's declared build command, skip keys, permissions, and screen list instead of guessing.

---

## 6. Navigation & State Seeding Cookbook

### Privacy Permissions
```bash
xcrun simctl privacy "$SIM_ID" grant photos "$BUNDLE_ID"
xcrun simctl privacy "$SIM_ID" grant camera "$BUNDLE_ID"
xcrun simctl privacy "$SIM_ID" grant location-always "$BUNDLE_ID"
xcrun simctl privacy "$SIM_ID" reset all "$BUNDLE_ID"
```

### Plist / UserDefaults Seeding
Always terminate the app before editing its preferences plist so `cfprefsd` picks up the new value on next launch:

```bash
xcrun simctl terminate "$SIM_ID" "$BUNDLE_ID" 2>/dev/null || true
CONTAINER="$(xcrun simctl get_app_container "$SIM_ID" "$BUNDLE_ID" data)"
PLIST="${CONTAINER}/Library/Preferences/${BUNDLE_ID}.plist"
/usr/libexec/PlistBuddy -c "Add :hasCompletedOnboarding bool true" "$PLIST" 2>/dev/null \
  || /usr/libexec/PlistBuddy -c "Set :hasCompletedOnboarding true" "$PLIST"
```

### Status Bar Cleanup
```bash
xcrun simctl status_bar "$SIM_ID" clear
```

---

## 7. Troubleshooting

| Issue | Cause / Fix |
| ----- | ----------- |
| `--mode framed` fails with `Could not find an on-screen Simulator window` | Ensure Simulator.app is open on an active desktop space (not minimized or on a headless SSH session without GUI). Enable **Window → Show Device Bezels** in Simulator.app. |
| `--mode framed` produces blank image or `screencapture` error | Grant **Screen Recording** permission to your terminal/agent host under **System Settings → Privacy & Security → Screen Recording**. Fallback to `--mode masked` (works headless without Screen Recording permission). |
| `--mode masked` shows black corners instead of transparent | JPEG does not support alpha transparency; `sim-capture.sh` uses `--mask=black` for JPEG and `--mask=alpha` for PNG. Use PNG for transparent corners/island. |
| App launches into onboarding despite plist edit | The app was still running when `PlistBuddy` edited the plist, or the key lives in an App Group container (`simctl get_app_container "$SIM_ID" "$BUNDLE_ID" groups`). Terminate first and check App Group preferences. |
| `xcodebuild` cannot find `.xcodeproj` | Check for `project.yml` (XcodeGen) or `Package.swift`, and generate the project before building. |
| Watch or Duo device unavailable | Run `scripts/sim-device.sh list` to see installed runtimes and models; install missing platform runtimes via `xcodebuild -downloadPlatform <platform>`. |
