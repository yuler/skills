#!/usr/bin/env bash
set -euo pipefail

# Discover, resolve, boot, or shut down Apple Simulators by dynamic preset,
# device name substring, or UDID without hardcoding host paths or device models.
#
# Usage:
#   sim-device.sh list [--json]
#   sim-device.sh resolve <preset|name|udid|booted> [--json]
#   sim-device.sh boot <preset|name|udid>
#   sim-device.sh shutdown <preset|name|udid|all>

PYTHON_BIN="/usr/bin/python3"
if [[ ! -x "$PYTHON_BIN" ]]; then
  PYTHON_BIN="$(command -v python3)"
fi

usage() {
  cat <<'EOF'
Usage:
  sim-device.sh list [--json]
  sim-device.sh resolve <target> [--json]
  sim-device.sh boot <target>
  sim-device.sh shutdown <target|all>

Targets:
  iphone   Newest available Dynamic Island iPhone (Pro Max / Pro preferred; excludes SE & 16e)
  ipad     Newest available iPad Pro 13-inch (fallback 12.9" / 11" / Air / any iPad)
  watch    Newest available Apple Watch (Ultra / Series 46mm+ preferred)
  duo      Foldable / dual-screen iPhone (Duo / Fold / Flip) if shipped in local Xcode
  fold     Alias for duo
  air      Newest available iPhone Air
  booted   Currently booted simulator (prefers iPhone if multiple are booted)
  <name>   Case-insensitive substring match against simulator name (e.g. "iPhone 17 Pro")
  <udid>   Exact simulator UDID
EOF
}

require_simctl() {
  if ! command -v xcrun >/dev/null 2>&1 || ! xcrun --find simctl >/dev/null 2>&1; then
    echo "Error: Xcode simctl not found. Install Xcode and verify with 'xcode-select -p'." >&2
    exit 1
  fi
}

run_resolver() {
  local mode="$1"
  local target="${2:-}"
  local as_json="${3:-0}"

  local py_script
  py_script="$(cat <<'PY'
import json
import re
import sys

mode = sys.argv[1]
target = sys.argv[2] if len(sys.argv) > 2 else ""
as_json = sys.argv[3] == "1" if len(sys.argv) > 3 else False

data = json.load(sys.stdin)
devices = []

def parse_runtime(rt_id: str):
    # e.g. com.apple.CoreSimulator.SimRuntime.iOS-26-3
    short = rt_id.rsplit(".", 1)[-1]
    m = re.match(r"([A-Za-z]+)-([\d-]+)$", short)
    if not m:
        return short, ()
    platform = m.group(1)
    ver = tuple(int(x) for x in m.group(2).split("-") if x.isdigit())
    return platform, ver

def format_runtime(platform: str, ver):
    return f"{platform} " + ".".join(str(v) for v in ver) if ver else platform

for rt_id, items in data.get("devices", {}).items():
    platform, ver = parse_runtime(rt_id)
    for item in items:
        if not item.get("isAvailable", True):
            continue
        devices.append({
            "udid": item["udid"],
            "name": item["name"],
            "state": item.get("state", "Unknown"),
            "runtime_id": rt_id,
            "platform": platform,
            "runtime_ver": ver,
            "runtime": format_runtime(platform, ver),
            "device_type": item.get("deviceTypeIdentifier", ""),
            "last_booted": item.get("lastBootedAt", ""),
        })

def model_number(name: str) -> int:
    m = re.search(r"\b(\d{1,2})\b", name)
    return int(m.group(1)) if m else 0

def is_dynamic_island_iphone(name: str) -> bool:
    low = name.lower()
    if "iphone" not in low:
        return False
    if any(tok in low for tok in ("se", "mini", "16e", "xr", "xs", "iphone x")):
        return False
    if any(tok in low for tok in ("air", "fold", "duo", "flip")):
        return True
    num = model_number(name)
    if num >= 15:
        return True
    if num == 14 and "pro" in low:
        return True
    return False

def is_fold_or_duo(name: str) -> bool:
    low = name.lower()
    return "iphone" in low and any(tok in low for tok in ("duo", "fold", "flip"))

def score_iphone(d):
    name = d["name"]
    low = name.lower()
    if "iphone" not in low:
        return None
    di = 1 if is_dynamic_island_iphone(name) else 0
    # Prefer Pro Max > Pro > standard/Plus > Air > others, newest generation first
    if "pro max" in low:
        tier = 5
    elif "pro" in low:
        tier = 4
    elif "plus" in low:
        tier = 3
    elif "air" in low:
        tier = 2
    elif is_fold_or_duo(name):
        tier = 2
    else:
        tier = 3 if di else 1
    booted = 1 if d["state"] == "Booted" else 0
    return (di, d["runtime_ver"], model_number(name), tier, booted, d["last_booted"])

def score_ipad(d):
    name = d["name"]
    low = name.lower()
    if "ipad" not in low:
        return None
    if "pro" in low and ("13-inch" in low or "12.9-inch" in low):
        tier = 5
    elif "pro" in low and "11-inch" in low:
        tier = 4
    elif "air" in low and "13-inch" in low:
        tier = 3
    elif "air" in low:
        tier = 2
    elif "mini" in low:
        tier = 1
    else:
        tier = 1
    # Extract M-chip generation if present (M5 > M4 > M3 > M2)
    m_chip = re.search(r"\bM(\d+)\b", name)
    chip_num = int(m_chip.group(1)) if m_chip else 0
    booted = 1 if d["state"] == "Booted" else 0
    return (d["runtime_ver"], tier, chip_num, booted, d["last_booted"])

def score_watch(d):
    name = d["name"]
    low = name.lower()
    if "apple watch" not in low:
        return None
    mm_match = re.search(r"(\d{2})mm", low)
    mm = int(mm_match.group(1)) if mm_match else 0
    if "ultra" in low:
        tier = 3
    elif "series" in low:
        tier = 2
    else:
        tier = 1
    booted = 1 if d["state"] == "Booted" else 0
    return (d["runtime_ver"], tier, model_number(name), mm, booted, d["last_booted"])

def score_duo(d):
    if not is_fold_or_duo(d["name"]):
        return None
    booted = 1 if d["state"] == "Booted" else 0
    return (d["runtime_ver"], model_number(d["name"]), booted, d["last_booted"])

def score_air(d):
    low = d["name"].lower()
    if "iphone" not in low or "air" not in low:
        return None
    booted = 1 if d["state"] == "Booted" else 0
    return (d["runtime_ver"], model_number(d["name"]), booted, d["last_booted"])

PRESET_SCORERS = {
    "iphone": score_iphone,
    "ipad": score_ipad,
    "watch": score_watch,
    "duo": score_duo,
    "fold": score_duo,
    "air": score_air,
}

def pick_best(preset_key):
    scorer = PRESET_SCORERS[preset_key]
    candidates = []
    for d in devices:
        sc = scorer(d)
        if sc is not None:
            candidates.append((sc, d))
    if not candidates:
        return None
    candidates.sort(key=lambda pair: pair[0], reverse=True)
    return candidates[0][1]

def clean_record(d, preset=None):
    rec = {
        "udid": d["udid"],
        "name": d["name"],
        "runtime": d["runtime"],
        "platform": d["platform"],
        "state": d["state"],
        "device_type": d["device_type"],
    }
    if preset:
        rec["preset"] = preset
    return rec

if mode == "list":
    summary = {}
    for p in ("iphone", "ipad", "watch", "duo", "air"):
        best = pick_best(p)
        summary[p] = clean_record(best, p) if best else None
    if as_json:
        print(json.dumps({"defaults": summary, "devices": [clean_record(d) for d in devices]}, indent=2))
        sys.exit(0)

    print("== Preset Defaults ==")
    for p in ("iphone", "ipad", "watch", "duo", "air"):
        rec = summary[p]
        if rec:
            print(f"  {p:<6} -> {rec['name']} [{rec['runtime']}] ({rec['state']}) {rec['udid']}")
        else:
            hint = ""
            if p == "watch":
                hint = " (install runtime: xcodebuild -downloadPlatform watchOS)"
            elif p == "duo":
                hint = " (not shipped in current Xcode Simulator runtime)"
            print(f"  {p:<6} -> <unavailable>{hint}")
    print("\n== All Available Simulators ==")
    for d in sorted(devices, key=lambda x: (x["platform"], x["runtime_ver"], x["name"]), reverse=True):
        print(f"  {d['name']:<32} {d['runtime']:<14} {d['state']:<10} {d['udid']}")
    sys.exit(0)

if mode == "resolve":
    t = target.strip()
    low = t.lower()
    chosen = None
    preset_used = None

    if low == "booted":
        booted = [d for d in devices if d["state"] == "Booted"]
        if not booted:
            print("Error: No booted simulator found. Specify a preset (iphone, ipad, watch, air) or run 'sim-device.sh boot <target>'.", file=sys.stderr)
            sys.exit(1)
        booted.sort(key=lambda d: (1 if "iphone" in d["name"].lower() else 0, d["runtime_ver"], d["last_booted"]), reverse=True)
        chosen = booted[0]
        preset_used = "booted"
    elif low in PRESET_SCORERS:
        preset_used = low
        chosen = pick_best(low)
        if not chosen:
            if low == "watch":
                print("Error: No available Apple Watch simulator found. Install watchOS runtime with: xcodebuild -downloadPlatform watchOS", file=sys.stderr)
            elif low in ("duo", "fold"):
                avail_iphones = [d["name"] for d in devices if "iphone" in d["name"].lower()]
                sample = ", ".join(dict.fromkeys(avail_iphones[:6])) or "none"
                print(f"Error: No Duo/Fold iPhone simulator is available in the active Xcode runtime. Available iPhones: {sample}", file=sys.stderr)
            else:
                print(f"Error: No available simulator matched preset '{low}'. Run 'sim-device.sh list' to inspect available devices.", file=sys.stderr)
            sys.exit(1)
    elif re.fullmatch(r"[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}", t):
        matches = [d for d in devices if d["udid"].lower() == low]
        if not matches:
            print(f"Error: Simulator UDID '{t}' not found among available devices.", file=sys.stderr)
            sys.exit(1)
        chosen = matches[0]
    else:
        # Exact name match first, then substring match, preferring newest runtime & booted state
        exact = [d for d in devices if d["name"].lower() == low]
        pool = exact if exact else [d for d in devices if low in d["name"].lower()]
        if not pool:
            print(f"Error: No available simulator matched '{t}'. Run 'sim-device.sh list' to inspect available devices.", file=sys.stderr)
            sys.exit(1)
        pool.sort(key=lambda d: (d["runtime_ver"], 1 if d["state"] == "Booted" else 0, d["last_booted"]), reverse=True)
        chosen = pool[0]

    rec = clean_record(chosen, preset_used)
    if as_json:
        print(json.dumps(rec, indent=2))
    else:
        print(rec["udid"])
    sys.exit(0)

print(f"Error: Unknown mode '{mode}'", file=sys.stderr)
sys.exit(1)
PY
)"
  xcrun simctl list devices available -j | "$PYTHON_BIN" -c "$py_script" "$mode" "$target" "$as_json"
}

main() {
  if [[ $# -lt 1 ]]; then
    usage >&2
    exit 1
  fi

  local cmd="$1"
  shift

  case "$cmd" in
    -h|--help|help)
      usage
      exit 0
      ;;
    list)
      require_simctl
      local as_json=0
      if [[ "${1:-}" == "--json" ]]; then
        as_json=1
      fi
      run_resolver list "" "$as_json"
      ;;
    resolve)
      require_simctl
      if [[ $# -lt 1 ]]; then
        echo "Error: 'resolve' requires a <target>." >&2
        usage >&2
        exit 1
      fi
      local target="$1"
      shift
      local as_json=0
      if [[ "${1:-}" == "--json" ]]; then
        as_json=1
      fi
      run_resolver resolve "$target" "$as_json"
      ;;
    boot)
      require_simctl
      if [[ $# -lt 1 ]]; then
        echo "Error: 'boot' requires a <target>." >&2
        usage >&2
        exit 1
      fi
      local target="$1"
      local udid
      udid="$(run_resolver resolve "$target" 0)"
      xcrun simctl boot "$udid" 2>/dev/null || true
      xcrun simctl bootstatus "$udid" -b >/dev/null
      echo "$udid"
      ;;
    shutdown)
      require_simctl
      if [[ $# -lt 1 ]]; then
        echo "Error: 'shutdown' requires a <target> or 'all'." >&2
        usage >&2
        exit 1
      fi
      if [[ "$1" == "all" ]]; then
        xcrun simctl shutdown all
      else
        local udid
        udid="$(run_resolver resolve "$1" 0)"
        xcrun simctl shutdown "$udid" 2>/dev/null || true
        echo "$udid"
      fi
      ;;
    *)
      echo "Error: Unknown subcommand '$cmd'." >&2
      usage >&2
      exit 1
      ;;
  esac
}

main "$@"
