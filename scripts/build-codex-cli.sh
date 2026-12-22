#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
source_root="${CODEX_CLI_SOURCE_ROOT:-$repo_root/codex-cli}"
target_dir="${CODEX_CLI_TARGET_DIR:-$repo_root/dsh-windows-bundle/build/codex-cli}"

if [[ ! -d "$source_root/.git" ]]; then
  echo "Codex CLI source checkout not found: $source_root" >&2
  exit 1
fi
branch="$(git -C "$source_root" branch --show-current)"
if [[ "$branch" != "dsh/context-window-model-list" ]]; then
  echo "Expected Codex CLI branch dsh/context-window-model-list; found: $branch" >&2
  exit 1
fi
xmake_bin="${XMAKE_BIN:-$(command -v xmake || command -v xmake.exe || true)}"
[[ -n "$xmake_bin" ]] || { echo "xmake is required to build Codex CLI." >&2; exit 1; }

cd "$source_root/codex-rs"
"$xmake_bin" build-codex
mkdir -p "$target_dir"
cp -- "$source_root/codex-rs/target/x86_64-pc-windows-gnu/release/codex.exe" "$target_dir/codex.exe"
printf 'Codex CLI ready: %s\n' "$target_dir/codex.exe"
