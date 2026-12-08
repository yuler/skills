#!/usr/bin/env bash
# Copy the layout-board template into a new directory.
# Usage: init.sh <target-dir> [title]   (title defaults to the target directory name)
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "usage: $0 <target-dir> [title]" >&2
  exit 64
fi

target=$1
title=${2:-$(basename "$target")}
template="$(cd "$(dirname "${BASH_SOURCE[0]}")/../template" && pwd)"

if [[ -e $target ]]; then
  echo "error: $target already exists; pick a new directory or edit the existing board" >&2
  exit 1
fi

mkdir -p "$target"
cp "$template"/{index.html,board.js,board.css,screens.js,screens.css} "$target"/

# Escape characters that are special in a sed replacement.
safe_title=$(printf '%s' "$title" | sed -e 's/[\/&|]/\\&/g')
sed -i.bak "s|{{TITLE}}|$safe_title|g" "$target/index.html" && rm -f "$target/index.html.bak"

echo "created $target"
echo "open: file://$(cd "$target" && pwd)/index.html"
