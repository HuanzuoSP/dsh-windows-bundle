#!/usr/bin/env bash
set -euo pipefail

mode="${1:---check}"
if (( $# > 1 )) || [[ "$mode" != --check && "$mode" != --install ]]; then
  echo "Usage: bash scripts/dsh-toolchain.sh [--check|--install]" >&2
  exit 2
fi
if [[ "${MSYSTEM:-}" != UCRT64 ]]; then
  echo "Open MSYS2 UCRT64 Bash and retry." >&2
  exit 1
fi

packages=()
command -v xmake >/dev/null || packages+=(mingw-w64-ucrt-x86_64-xmake)
[[ -x /ucrt64/bin/gcc.exe && -x /ucrt64/bin/g++.exe ]] || packages+=(mingw-w64-ucrt-x86_64-gcc)
[[ -x /ucrt64/bin/dlltool.exe && -x /ucrt64/bin/ld.exe ]] || packages+=(mingw-w64-ucrt-x86_64-binutils)

# A Windows SDK installed by WinGet may not yet be on this shell's PATH.
find_sdk() {
  if dotnet --version >/dev/null 2>&1; then return 0; fi
  local root
  root="$(cygpath -u "${PROGRAMFILES:-C:/Program Files}")/dotnet"
  if [[ -x "$root/dotnet.exe" ]] && "$root/dotnet.exe" --version >/dev/null 2>&1; then
    export PATH="$root:$PATH"
    echo "Add $root to PATH or reopen UCRT64 before building."
    return 0
  fi
  return 1
}

if [[ "$mode" == --install ]]; then
  if (( ${#packages[@]} )); then
    pacman -S --needed "${packages[@]}"
    hash -r
  fi
  if ! find_sdk; then
    if ! command -v winget.exe >/dev/null; then
      echo "Install the Windows x64 .NET 10 SDK from https://dotnet.microsoft.com/download/dotnet/10.0 and reopen UCRT64." >&2
      exit 1
    fi
    winget.exe install --exact --id Microsoft.DotNet.SDK.10 --source winget --architecture x64
  fi
fi

missing=0
for tool in xmake /ucrt64/bin/{gcc,g++,dlltool,ld}.exe; do
  if version=$("$tool" --version 2>/dev/null); then
    printf '%s\n' "${version%%$'\n'*}"
  else
    echo "Missing or unusable: $tool" >&2
    missing=1
  fi
done
if find_sdk; then
  echo ".NET SDK $(dotnet --version)"
else
  echo "Missing .NET SDK (the runtime alone is insufficient)." >&2
  missing=1
fi
if (( missing )); then
  echo "Run: bash scripts/dsh-toolchain.sh --install" >&2
  exit 1
fi
