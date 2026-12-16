#!/usr/bin/env bash
# Open X compose in the default browser with pre-filled tweet text.
set -euo pipefail

TEXT="${1:?Usage: open-compose.sh \"tweet text\"}"

ENCODED="$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "$TEXT")"
URL="https://x.com/intent/tweet?text=${ENCODED}"

case "$(uname -s)" in
  Darwin) open "$URL" ;;
  Linux)
    if command -v setsid >/dev/null 2>&1; then
      setsid xdg-open "$URL" </dev/null >/dev/null 2>&1 &
    else
      nohup xdg-open "$URL" </dev/null >/dev/null 2>&1 &
    fi
    disown 2>/dev/null || true
    ;;
  *)
    echo "Unsupported OS: $(uname -s). Open this URL manually:" >&2
    echo "$URL" >&2
    exit 1
    ;;
esac
