#!/usr/bin/env bash
# Scaffold a layout board or sync the shared _board/ shell.
# Usage:
#   init.sh <target-dir> [title]       Create a new board (uses ../_board when under prototypes/)
#   init.sh --sync <prototypes-dir>    Sync prototypes/_board/{board.css,board.js} to latest template
set -euo pipefail

template="$(cd "$(dirname "${BASH_SOURCE[0]}")/../template" && pwd)"

usage() {
  echo "usage: $0 <target-dir> [title]" >&2
  echo "       $0 --sync <prototypes-dir>" >&2
  exit 64
}

sync_board_shell() {
  local board_dir=$1
  mkdir -p "$board_dir"
  cp "$template"/{board.js,board.css} "$board_dir"/
  echo "synced $board_dir"
}

if [[ $# -lt 1 ]]; then
  usage
fi

if [[ "$1" == "--sync" ]]; then
  [[ $# -eq 2 ]] || usage
  dir="${2%/}"
  if [[ "$(basename "$dir")" == "_board" ]]; then
    board_dir="$dir"
  elif [[ "$(basename "$dir")" == "prototypes" ]]; then
    board_dir="$dir/_board"
  elif [[ -d "$dir/prototypes" ]]; then
    board_dir="$dir/prototypes/_board"
  else
    echo "error: expected a prototypes/ directory (or repo root containing prototypes/): $dir" >&2
    exit 1
  fi
  sync_board_shell "$board_dir"
  exit 0
fi

target="${1%/}"
title=${2:-$(basename "$target")}

if [[ -e $target ]]; then
  echo "error: $target already exists; pick a new directory or edit the existing board" >&2
  exit 1
fi

parent_raw="$(dirname "$target")"
mkdir -p "$parent_raw"
parent_abs="$(cd "$parent_raw" && pwd)"

mkdir -p "$target"
if [[ "$(basename "$parent_abs")" == "prototypes" ]]; then
  sync_board_shell "$parent_abs/_board"
  cp "$template"/{index.html,screens.js,screens.css} "$target"/
  board_path="../_board"
else
  cp "$template"/{index.html,board.js,board.css,screens.js,screens.css} "$target"/
  board_path="."
fi

# Escape characters that are special in a sed replacement.
safe_title=$(printf '%s' "$title" | sed -e 's/[\/&|]/\\&/g')
sed -i.bak \
  -e "s|{{TITLE}}|$safe_title|g" \
  -e "s|{{BOARD_PATH}}|$board_path|g" \
  "$target/index.html" && rm -f "$target/index.html.bak"

target_abs="$(cd "$target" && pwd)"
echo "created $target"
echo "open: file://$target_abs/index.html"

if [[ "$(basename "$parent_abs")" == "prototypes" ]]; then
  repo_root="$(dirname "$parent_abs")"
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
