#!/usr/bin/env bash
set -euo pipefail

# Capture a screenshot from an Apple Simulator with clean 9:41 status bar,
# optional appearance switching, raw/masked/framed capture modes, and PNG/JPEG output.
#
# Usage:
#   sim-capture.sh --out <file> [options]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEVICE_SCRIPT="${SCRIPT_DIR}/sim-device.sh"
PYTHON_BIN="/usr/bin/python3"
if [[ ! -x "$PYTHON_BIN" ]]; then
  PYTHON_BIN="$(command -v python3)"
fi

usage() {
  cat <<'EOF'
Usage:
  sim-capture.sh --out <path> [options]

Options:
  --device <target>        Preset (iphone|ipad|watch|duo|fold|air|booted), device name, or UDID
                           Default: iphone
  --out <path>             Destination image path (required). Parent dirs are created automatically.
  --mode <mode>            Capture mode:
                             raw     Unmasked rectangular framebuffer (default; best for App Store / ASO)
                             masked  Display mask applied (alpha rounded corners + cutout for PNG, black for JPEG)
                             framed  Simulator.app window capture (shows device bezel + Dynamic Island)
  --format <png|jpeg>      Output format (default: inferred from --out extension, else png)
  --quality <1-100>        JPEG quality when --format jpeg (default: 90)
  --status-bar <policy>    Status bar override policy:
                             clean   Apple 9:41, full Wi-Fi/cellular, 100% charged (default)
                             keep    Do not touch status bar overrides
                             clear   Clear existing status bar overrides before capturing
  --appearance <style>     Optional UI appearance before capture: light | dark
  --delay <seconds>        Optional sleep before capture (default: 0)
  -h, --help               Show this help message
EOF
}

DEVICE="iphone"
OUT_PATH=""
MODE="raw"
FORMAT=""
QUALITY="90"
STATUS_BAR="clean"
APPEARANCE=""
DELAY="0"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --device)
      DEVICE="${2:-}"; shift 2 ;;
    --out)
      OUT_PATH="${2:-}"; shift 2 ;;
    --mode)
      MODE="${2:-}"; shift 2 ;;
    --format)
      FORMAT="${2:-}"; shift 2 ;;
    --quality)
      QUALITY="${2:-}"; shift 2 ;;
    --status-bar)
      STATUS_BAR="${2:-}"; shift 2 ;;
    --appearance)
      APPEARANCE="${2:-}"; shift 2 ;;
    --delay)
      DELAY="${2:-}"; shift 2 ;;
    -h|--help)
      usage; exit 0 ;;
    *)
      echo "Error: Unknown argument '$1'." >&2
      usage >&2
      exit 1 ;;
  esac
done

if [[ -z "$OUT_PATH" ]]; then
  echo "Error: --out <path> is required." >&2
  usage >&2
  exit 1
fi

case "$MODE" in
  raw|masked|framed) ;;
  *) echo "Error: --mode must be raw, masked, or framed (got '$MODE')." >&2; exit 1 ;;
esac

case "$STATUS_BAR" in
  clean|keep|clear) ;;
  *) echo "Error: --status-bar must be clean, keep, or clear (got '$STATUS_BAR')." >&2; exit 1 ;;
esac

if [[ -n "$APPEARANCE" && "$APPEARANCE" != "light" && "$APPEARANCE" != "dark" ]]; then
  echo "Error: --appearance must be light or dark (got '$APPEARANCE')." >&2
  exit 1
fi

if [[ -z "$FORMAT" ]]; then
  ext="${OUT_PATH##*.}"
  ext_lower="$(printf '%s' "$ext" | tr '[:upper:]' '[:lower:]')"
  case "$ext_lower" in
    jpg|jpeg) FORMAT="jpeg" ;;
    *) FORMAT="png" ;;
  esac
else
  FORMAT="$(printf '%s' "$FORMAT" | tr '[:upper:]' '[:lower:]')"
  if [[ "$FORMAT" == "jpg" ]]; then
    FORMAT="jpeg"
  fi
  if [[ "$FORMAT" != "png" && "$FORMAT" != "jpeg" ]]; then
    echo "Error: --format must be png or jpeg (got '$FORMAT')." >&2
    exit 1
  fi
fi

# Resolve device info & ensure booted
INFO_JSON="$("$DEVICE_SCRIPT" resolve "$DEVICE" --json)"
UDID="$("$PYTHON_BIN" -c 'import json,sys; print(json.load(sys.stdin)["udid"])' <<< "$INFO_JSON")"
DEV_NAME="$("$PYTHON_BIN" -c 'import json,sys; print(json.load(sys.stdin)["name"])' <<< "$INFO_JSON")"
PLATFORM="$("$PYTHON_BIN" -c 'import json,sys; print(json.load(sys.stdin)["platform"])' <<< "$INFO_JSON")"
STATE="$("$PYTHON_BIN" -c 'import json,sys; print(json.load(sys.stdin)["state"])' <<< "$INFO_JSON")"

if [[ "$STATE" != "Booted" ]]; then
  xcrun simctl boot "$UDID" 2>/dev/null || true
  xcrun simctl bootstatus "$UDID" -b >/dev/null
fi

# Apply appearance if requested
if [[ -n "$APPEARANCE" ]]; then
  xcrun simctl ui "$UDID" appearance "$APPEARANCE" 2>/dev/null || true
  sleep 0.6
fi

# Apply status bar policy (watchOS does not support cellular/wifi override flags)
if [[ "$STATUS_BAR" == "clean" ]]; then
  if [[ "$PLATFORM" == "watchOS" ]]; then
    xcrun simctl status_bar "$UDID" override \
      --time "9:41" \
      --batteryState charged \
      --batteryLevel 100 2>/dev/null || true
  else
    xcrun simctl status_bar "$UDID" override \
      --time "9:41" \
      --dataNetwork wifi \
      --wifiMode active \
      --wifiBars 3 \
      --cellularMode active \
      --cellularBars 4 \
      --operatorName "" \
      --batteryState charged \
      --batteryLevel 100 2>/dev/null || true
  fi
elif [[ "$STATUS_BAR" == "clear" ]]; then
  xcrun simctl status_bar "$UDID" clear 2>/dev/null || true
fi

if [[ "$DELAY" != "0" ]]; then
  sleep "$DELAY"
fi

mkdir -p "$(dirname "$OUT_PATH")"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/sim-capture.XXXXXX")"
TMP_PNG="${TMP_DIR}/capture.png"
cleanup() {
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

find_simulator_window_id() {
  local target_name="$1"
  /usr/bin/swift - "$target_name" <<'SWIFT'
import CoreGraphics
import Foundation

let target = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ""
let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
    exit(1)
}

var exactMatch: Int?
var fallbackMatch: Int?

for win in list {
    guard let owner = win[kCGWindowOwnerName as String] as? String, owner == "Simulator" else { continue }
    let layer = win[kCGWindowLayer as String] as? Int ?? 0
    guard layer == 0 else { continue }
    guard let wid = win[kCGWindowNumber as String] as? Int else { continue }
    let title = win[kCGWindowName as String] as? String ?? ""
    if let bounds = win[kCGWindowBounds as String] as? [String: Any] {
        let w = bounds["Width"] as? Double ?? 0
        let h = bounds["Height"] as? Double ?? 0
        if w < 100 || h < 100 { continue }
    }
    if !target.isEmpty && title.localizedCaseInsensitiveContains(target) {
        exactMatch = wid
        break
    }
    if fallbackMatch == nil {
        fallbackMatch = wid
    }
}

if let wid = exactMatch ?? fallbackMatch {
    print(wid)
    exit(0)
}
exit(1)
SWIFT
}

if [[ "$MODE" == "raw" ]]; then
  if ! err="$(xcrun simctl io "$UDID" screenshot --type=png --mask=ignored "$TMP_PNG" 2>&1)"; then
    echo "$err" >&2
    exit 1
  fi
elif [[ "$MODE" == "masked" ]]; then
  mask_policy="alpha"
  if [[ "$FORMAT" == "jpeg" ]]; then
    mask_policy="black"
  fi
  if ! err="$(xcrun simctl io "$UDID" screenshot --type=png --mask="$mask_policy" "$TMP_PNG" 2>&1)"; then
    echo "$err" >&2
    exit 1
  fi
elif [[ "$MODE" == "framed" ]]; then
  open -a Simulator --args -CurrentDeviceUDID "$UDID" >/dev/null 2>&1 || open -a Simulator
  sleep 1.2
  WID="$(find_simulator_window_id "$DEV_NAME" || true)"
  if [[ -z "$WID" ]]; then
    echo "Error: Could not find an on-screen Simulator window for '$DEV_NAME'." >&2
    echo "Ensure Simulator.app is visible on the active display (with Window > Show Device Bezels enabled) and Screen Recording permission is granted." >&2
    exit 1
  fi
  if ! /usr/sbin/screencapture -l "$WID" -o -x "$TMP_PNG"; then
    echo "Error: screencapture failed. Check macOS System Settings > Privacy & Security > Screen Recording." >&2
    exit 1
  fi
fi

if [[ "$FORMAT" == "jpeg" ]]; then
  /usr/bin/sips -s format jpeg -s formatOptions "$QUALITY" "$TMP_PNG" --out "$OUT_PATH" >/dev/null
else
  cp "$TMP_PNG" "$OUT_PATH"
fi

if [[ ! -s "$OUT_PATH" ]]; then
  echo "Error: Screenshot output file is missing or empty: $OUT_PATH" >&2
  exit 1
fi

DIMS="$(/usr/bin/sips -g pixelWidth -g pixelHeight "$OUT_PATH" 2>/dev/null | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{printf "%sx%s", w, h}')"
BYTES="$(stat -f%z "$OUT_PATH")"
echo "Captured ${DEV_NAME} (${MODE}, ${FORMAT}, ${DIMS}, ${BYTES} bytes) -> ${OUT_PATH}"
