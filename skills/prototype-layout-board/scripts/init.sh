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

target_abs="$(cd "$target" && pwd)"
echo "created $target"
echo "open: file://$target_abs/index.html"

parent_dir="$(dirname "$target_abs")"
if [[ "$(basename "$parent_dir")" == "prototypes" ]]; then
  repo_root="$(dirname "$parent_dir")"
  if [[ -f "$repo_root/mise.toml" ]]; then
    if [[ ! -e "$repo_root/scripts/prototypes.sh" ]]; then
      mkdir -p "$repo_root/scripts"
      cp "$template/prototypes.sh" "$repo_root/scripts/prototypes.sh"
      chmod +x "$repo_root/scripts/prototypes.sh"
      echo "created $repo_root/scripts/prototypes.sh"
    fi
    if ! grep -qE '^\[tasks\.("prototypes"|prototypes)\]' "$repo_root/mise.toml"; then
      echo "note: add [tasks.prototypes] (and gum = \"0.17.0\" in [tools] if missing) to $repo_root/mise.toml"
    fi
  fi
fi
