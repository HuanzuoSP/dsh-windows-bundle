#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: bash scripts/build-dsh-bundle.sh [options]

Assemble the final DSH bundle directory.

Options:
  --output <path>       Output bundle directory (default: <repo>/build/bundle/dsh-windows-bundle)
  --app <path>          DSH unpacked app directory (default: <repo>/build/dsh/win-unpacked)
  --plugins <path>      Plugin package directory (default: <repo>/build/plugins)
  --msys2-root <path>   Complete isolated MSYS2 root (default: <repo>/build/msys2-root)
  --codex-cli <path>    Patched Codex CLI executable to include (default: <repo>/build/codex-cli/codex.exe)
  --dsh-source <path>   DSH seam source for license/notices (default: DSH_SOURCE_ROOT or vendor/deepseek-harness)
  --skip-profile        Do not seed the DSH desktop profile
  --force               Replace an existing output directory
  -h, --help            Show this help
EOF
}

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
output="$repo_root/build/bundle/dsh-windows-bundle"
app="$repo_root/build/dsh/win-unpacked"
plugins="$repo_root/build/plugins"
msys2_root="$repo_root/build/msys2-root"
codex_cli="$repo_root/build/codex-cli/codex.exe"
dsh_source="${DSH_SOURCE_ROOT:-$repo_root/vendor/deepseek-harness}"
force=0
skip_profile=0

while (($#)); do
  case "$1" in
    --output)
      [[ $# -ge 2 ]] || { echo "--output needs a value" >&2; exit 64; }
      output="$2"
      shift 2
      ;;
    --output=*)
      output="${1#*=}"
      shift
      ;;
    --app)
      [[ $# -ge 2 ]] || { echo "--app needs a value" >&2; exit 64; }
      app="$2"
      shift 2
      ;;
    --app=*)
      app="${1#*=}"
      shift
      ;;
    --plugins)
      [[ $# -ge 2 ]] || { echo "--plugins needs a value" >&2; exit 64; }
      plugins="$2"
      shift 2
      ;;
    --plugins=*)
      plugins="${1#*=}"
      shift
      ;;
    --msys2-root)
      [[ $# -ge 2 ]] || { echo "--msys2-root needs a value" >&2; exit 64; }
      msys2_root="$2"
      shift 2
      ;;
    --msys2-root=*)
      msys2_root="${1#*=}"
      shift
      ;;
    --codex-cli)
      [[ $# -ge 2 ]] || { echo "--codex-cli needs a value" >&2; exit 64; }
      codex_cli="$2"
      shift 2
      ;;
    --codex-cli=*)
      codex_cli="${1#*=}"
      shift
      ;;
    --dsh-source)
      [[ $# -ge 2 ]] || { echo "--dsh-source needs a value" >&2; exit 64; }
      dsh_source="$2"
      shift 2
      ;;
    --dsh-source=*)
      dsh_source="${1#*=}"
      shift
      ;;
    --force)
      force=1
      shift
      ;;
    --skip-profile)
      skip_profile=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "unknown option: $1" >&2
      usage >&2
      exit 64
      ;;
  esac
done

fail() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

to_unix_path() {
  local value="$1"
  if [[ "$value" =~ ^[A-Za-z]:[\\/] ]] && command -v cygpath >/dev/null 2>&1; then
    cygpath -u "$value"
  else
    printf '%s\n' "$value"
  fi
}

app="$(to_unix_path "$app")"
plugins="$(to_unix_path "$plugins")"
msys2_root="$(to_unix_path "$msys2_root")"
codex_cli="$(to_unix_path "$codex_cli")"
output="$(to_unix_path "$output")"
dsh_source="$(to_unix_path "$dsh_source")"

[[ -f "$app/DeepSeek Harness.exe" ]] || fail "DSH unpacked app not found: $app"
[[ -f "$msys2_root/usr/bin/bash.exe" ]] || fail "complete MSYS2 root not found: $msys2_root"
[[ -f "$msys2_root/usr/bin/msys-2.0.dll" ]] || fail "patched msys-2.0.dll not found in $msys2_root"
[[ -f "$codex_cli" ]] || fail "patched Codex CLI not found: $codex_cli (run xmake codex-cli)"
[[ -d "$plugins" ]] || fail "plugin package directory not found: $plugins"
compgen -G "$plugins/*.tgz" >/dev/null || fail "no plugin .tgz packages found in $plugins"
[[ -f "$repo_root/launch.cmd" ]] || fail "launcher not found: $repo_root/launch.cmd"
[[ -f "$dsh_source/LICENSE" ]] || fail "DSH LICENSE not found: $dsh_source/LICENSE"
[[ -f "$dsh_source/THIRD_PARTY_NOTICES.md" ]] || fail "DSH THIRD_PARTY_NOTICES.md not found: $dsh_source/THIRD_PARTY_NOTICES.md"
[[ -f "$repo_root/plugins/dsh-bash-ucrt64/LICENSE" ]] || fail "dsh-bash-ucrt64 LICENSE not found"
[[ -f "$repo_root/plugins/codex-plugin-dsh/LICENSE" ]] || fail "codex-plugin-dsh LICENSE not found"
[[ -f "$repo_root/licenses/THIRD_PARTY_NOTICES.md" ]] || fail "bundle THIRD_PARTY_NOTICES.md not found"
[[ -f "$repo_root/licenses/MSYS2-runtime/GPL-3.0-or-later.txt" ]] || fail "GPL license text not found"
[[ -f "$repo_root/licenses/MSYS2-runtime/SOURCE-OFFER.md" ]] || fail "MSYS2 source offer not found"

if [[ -e "$output" ]]; then
  if [[ "$force" -ne 1 ]]; then
    fail "output already exists: $output (pass --force to replace it)"
  fi
  rm -rf -- "$output"
fi
mkdir -p "$(dirname -- "$output")"
staging="${output}.tmp.$$"
cleanup() {
  rm -rf -- "$staging"
}
trap cleanup EXIT

printf 'Assembling bundle: %s\n' "$output"
mkdir -p "$staging/app" "$staging/plugins" \
  "$staging/codex" \
  "$staging/LICENSES/DSH" \
  "$staging/LICENSES/dsh-bash-ucrt64" \
  "$staging/LICENSES/codex-plugin-dsh" \
  "$staging/LICENSES/MSYS2-runtime"
cp -a -- "$app" "$staging/app/win-unpacked"
cp -a -- "$msys2_root" "$staging/msys2"
cp -a -- "$codex_cli" "$staging/codex/codex.exe"
cp -a -- "$plugins"/. "$staging/plugins/"
cp -a -- "$repo_root/launch.cmd" "$staging/launch.cmd"
cp -a -- "$dsh_source/LICENSE" "$staging/LICENSES/DSH/LICENSE"
cp -a -- "$dsh_source/THIRD_PARTY_NOTICES.md" "$staging/LICENSES/DSH/THIRD_PARTY_NOTICES.md"
cp -a -- "$repo_root/plugins/dsh-bash-ucrt64/LICENSE" "$staging/LICENSES/dsh-bash-ucrt64/LICENSE"
cp -a -- "$repo_root/plugins/codex-plugin-dsh/LICENSE" "$staging/LICENSES/codex-plugin-dsh/LICENSE"
cp -a -- "$repo_root/licenses/MSYS2-runtime/GPL-3.0-or-later.txt" \
  "$staging/LICENSES/MSYS2-runtime/GPL-3.0-or-later.txt"
cp -a -- "$repo_root/licenses/MSYS2-runtime/SOURCE-OFFER.md" \
  "$staging/LICENSES/MSYS2-runtime/SOURCE-OFFER.md"
cp -a -- "$repo_root/licenses/THIRD_PARTY_NOTICES.md" "$staging/THIRD_PARTY_NOTICES.md"

if [[ "$skip_profile" -ne 1 ]]; then
  bash "$repo_root/scripts/seed-dsh-profile.sh" \
    --app "$staging/app/win-unpacked" \
    --plugins "$staging/plugins" \
    --dsh-home "$staging/data/dsh-home"
fi

mv -- "$staging" "$output"
trap - EXIT
printf 'Bundle ready: %s\n' "$output"
printf 'Launcher: %s\n' "$output/launch.cmd"
