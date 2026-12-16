#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: bash scripts/build-msys2-root.sh [options]

Build a complete, self-contained MSYS2 root and deploy the patched runtime into it.

Options:
  --root <path>                Target root (default: <repo>/build/msys2-root)
  --installer <path>           MSYS2 installer executable (default: cached pinned installer)
  --runtime-build-root <path>  msys2-runtime build root (default: <repo>/build/msys2)
  --packages <file>            Extra package list (default: scripts/msys2-root-packages.txt)
  --force                      Remove an existing target root first
  --check                      Validate prerequisites only
  -h, --help                   Show this help

The default installer is msys2-x86_64-20261120.exe, downloaded from
repo.msys2.org into <repo>/build/cache when missing and checked against its
pinned SHA-256. Set DSH_MSYS2_INSTALLER to use a local installer instead.
EOF
}

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
root="$repo_root/build/msys2-root"
installer="${DSH_MSYS2_INSTALLER:-}"
runtime_build_root="${DSH_MSYS2_RUNTIME_BUILD_ROOT:-$repo_root/build/msys2}"
packages_file="$repo_root/scripts/msys2-root-packages.txt"
force=0
check_only=0

while (($#)); do
  case "$1" in
    --root)
      [[ $# -ge 2 ]] || { echo "--root needs a value" >&2; exit 64; }
      root="$2"
      shift 2
      ;;
    --root=*)
      root="${1#*=}"
      shift
      ;;
    --installer)
      [[ $# -ge 2 ]] || { echo "--installer needs a value" >&2; exit 64; }
      installer="$2"
      shift 2
      ;;
    --installer=*)
      installer="${1#*=}"
      shift
      ;;
    --runtime-build-root)
      [[ $# -ge 2 ]] || { echo "--runtime-build-root needs a value" >&2; exit 64; }
      runtime_build_root="$2"
      shift 2
      ;;
    --runtime-build-root=*)
      runtime_build_root="${1#*=}"
      shift
      ;;
    --packages)
      [[ $# -ge 2 ]] || { echo "--packages needs a value" >&2; exit 64; }
      packages_file="$2"
      shift 2
      ;;
    --packages=*)
      packages_file="${1#*=}"
      shift
      ;;
    --force)
      force=1
      shift
      ;;
    --check)
      check_only=1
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

[[ ${MSYSTEM:-} == UCRT64 ]] || fail "run this script from the MSYS2 UCRT64 Bash (MSYSTEM=UCRT64)"
command -v cygpath >/dev/null 2>&1 || fail "cygpath is required in the MSYS2 UCRT64 shell"

default_installer_version="20261120"
default_installer_sha256="8b715fa9e2a667f5c21b34a02d75185eead325370b9a7e5851cf56ae09160370"
default_installer="$repo_root/build/cache/msys2-x86_64-${default_installer_version}.exe"
default_installer_url="https://repo.msys2.org/distrib/x86_64/msys2-x86_64-${default_installer_version}.exe"
using_default_installer=0
if [[ -z "$installer" ]]; then
  installer="$default_installer"
  using_default_installer=1
fi
if [[ "$installer" =~ ^[A-Za-z]:[\\/] ]]; then
  installer="$(cygpath -u "$installer")"
fi
if [[ "$root" =~ ^[A-Za-z]:[\\/] ]]; then
  root="$(cygpath -u "$root")"
fi
if [[ "$runtime_build_root" =~ ^[A-Za-z]:[\\/] ]]; then
  runtime_build_root="$(cygpath -u "$runtime_build_root")"
fi
if [[ "$packages_file" =~ ^[A-Za-z]:[\\/] ]]; then
  packages_file="$(cygpath -u "$packages_file")"
fi
if [[ "$root" != /* ]]; then
  fail "target root must be an absolute path: $root"
fi

[[ -f "$packages_file" ]] || fail "package list not found: $packages_file"
[[ -d "$runtime_build_root/runtime-package/msys2-runtime" ]] \
  || fail "msys2-runtime build tree not found: $runtime_build_root (run scripts/xmake-msys2-runtime.sh first)"

if [[ ! -f "$installer" && "$using_default_installer" -eq 1 ]]; then
  mkdir -p "$(dirname -- "$installer")"
  command -v curl >/dev/null 2>&1 || fail "curl is required to download the default MSYS2 installer"
  printf 'Downloading MSYS2 installer: %s\n' "$default_installer_url"
  curl -fL --retry 3 --output "${installer}.tmp" "$default_installer_url"
  if [[ "$(sha256sum "${installer}.tmp" | cut -d' ' -f1)" != "$default_installer_sha256" ]]; then
    rm -f -- "${installer}.tmp"
    fail "downloaded MSYS2 installer SHA-256 does not match the pinned value"
  fi
  mv -- "${installer}.tmp" "$installer"
fi
[[ -f "$installer" ]] || fail "MSYS2 installer not found: $installer"
if [[ "$using_default_installer" -eq 1 ]]; then
  actual_sha="$(sha256sum "$installer" | cut -d' ' -f1)"
  [[ "$actual_sha" == "$default_installer_sha256" ]] \
    || fail "cached MSYS2 installer SHA-256 mismatch: $actual_sha"
fi

if [[ "$check_only" -eq 1 ]]; then
  printf 'MSYS2 installer: %s\n' "$installer"
  printf 'Target root: %s\n' "$root"
  printf 'Runtime build root: %s\n' "$runtime_build_root"
  printf 'Package list: %s\n' "$packages_file"
  exit 0
fi

root_normalized="${root%/}"
if [[ -z "$root_normalized" || "$root_normalized" == "$repo_root" ]]; then
  fail "refusing to use unsafe target root: $root"
fi
if [[ -e "$root" ]]; then
  if [[ "$force" -ne 1 ]]; then
    fail "target root already exists: $root (pass --force to recreate it)"
  fi
  rm -rf -- "$root"
fi
mkdir -p "$(dirname -- "$root")"

root_win="$(cygpath -w "$root")"
printf 'Installing MSYS2 base into %s\n' "$root"
"$installer" in --confirm-command --accept-licenses --accept-messages --root "$root_win"

root_bash="$root/usr/bin/bash.exe"
[[ -f "$root_bash" ]] || fail "MSYS2 base install did not produce $root_bash"

packages=()
while IFS= read -r line || [[ -n "$line" ]]; do
  line="${line%%#*}"
  line="$(printf '%s' "$line" | tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  [[ -n "$line" ]] && packages+=("$line")
done < "$packages_file"

if ((${#packages[@]})); then
  package_args="$(printf '%q ' "${packages[@]}")"
  printf 'Installing extra MSYS2 packages: %s\n' "${packages[*]}"
  MSYSTEM=UCRT64 CHERE_INVOKING=1 MSYS2_PATH_TYPE=inherit \
    "$root_bash" -lc "/usr/bin/pacman -Sy --noconfirm && /usr/bin/pacman -S --needed --noconfirm $package_args"
fi

printf 'Deploying the patched MSYS2 runtime\n'
bash "$repo_root/scripts/deploy-msys2-runtime.sh" \
  --build-root "$runtime_build_root" \
  --root "$root"

find "$root/usr/bin" -maxdepth 1 -type f \( -name 'msys-2.0.dll.bak-*' -o -name 'strace.exe.bak-*' \) -delete 2>/dev/null || true
grep -aqF 'DSH namespace marker' "$root/usr/bin/msys-2.0.dll" \
  || fail "patched msys-2.0.dll marker was not found in the built root"

MSYSTEM=UCRT64 CHERE_INVOKING=1 MSYS2_PATH_TYPE=inherit \
  "$root_bash" -lc "/usr/bin/pacman -Q" > "$root/dsh-msys2-packages.txt"
rm -rf -- "$root/var/cache/pacman/pkg" "$root/tmp"/* "$root/home"/* 2>/dev/null || true

printf 'Complete MSYS2 root ready: %s\n' "$root"
