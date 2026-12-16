#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: bash scripts/make-msys2-source-bundle.sh [options]

Create the GPL corresponding-source archive for the patched MSYS2 runtime.

Options:
  --build-root <path>       MSYS2 build root (default: <repo>/build/msys2)
  --output <file>           Output archive (default: <repo>/build/sources/...)
  --runtime-version <ver>   MSYS2 runtime package version
  --runtime-commit <sha>    MSYS2 runtime source commit
  --packages-commit <sha>   MSYS2-packages recipe commit
  --patch-variant <name>    clean or dev
  --patch-hash <sha256>     SHA-256 of the applied DSH patch
  -h, --help                Show this help
EOF
}

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
build_root="${DSH_MSYS2_RUNTIME_BUILD_ROOT:-$repo_root/build/msys2}"
runtime_version=""
runtime_commit=""
packages_commit=""
patch_variant=""
patch_hash=""
output=""

while (($#)); do
  case "$1" in
    --build-root)
      [[ $# -ge 2 ]] || { echo "--build-root needs a value" >&2; exit 64; }
      build_root="$2"
      shift 2
      ;;
    --build-root=*)
      build_root="${1#*=}"
      shift
      ;;
    --output)
      [[ $# -ge 2 ]] || { echo "--output needs a value" >&2; exit 64; }
      output="$2"
      shift 2
      ;;
    --output=*)
      output="${1#*=}"
      shift
      ;;
    --runtime-version)
      [[ $# -ge 2 ]] || { echo "--runtime-version needs a value" >&2; exit 64; }
      runtime_version="$2"
      shift 2
      ;;
    --runtime-version=*)
      runtime_version="${1#*=}"
      shift
      ;;
    --runtime-commit)
      [[ $# -ge 2 ]] || { echo "--runtime-commit needs a value" >&2; exit 64; }
      runtime_commit="$2"
      shift 2
      ;;
    --runtime-commit=*)
      runtime_commit="${1#*=}"
      shift
      ;;
    --packages-commit)
      [[ $# -ge 2 ]] || { echo "--packages-commit needs a value" >&2; exit 64; }
      packages_commit="$2"
      shift 2
      ;;
    --packages-commit=*)
      packages_commit="${1#*=}"
      shift
      ;;
    --patch-variant)
      [[ $# -ge 2 ]] || { echo "--patch-variant needs a value" >&2; exit 64; }
      patch_variant="$2"
      shift 2
      ;;
    --patch-variant=*)
      patch_variant="${1#*=}"
      shift
      ;;
    --patch-hash)
      [[ $# -ge 2 ]] || { echo "--patch-hash needs a value" >&2; exit 64; }
      patch_hash="$2"
      shift 2
      ;;
    --patch-hash=*)
      patch_hash="${1#*=}"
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

[[ -n "$runtime_version" ]] || fail "--runtime-version is required"
[[ "$runtime_commit" =~ ^[0-9a-f]{40}$ ]] || fail "--runtime-commit must be a 40-digit commit hash"
[[ "$packages_commit" =~ ^[0-9a-f]{40}$ ]] || fail "--packages-commit must be a 40-digit commit hash"
[[ "$patch_variant" == "clean" || "$patch_variant" == "dev" ]] || fail "--patch-variant must be clean or dev"
[[ "$patch_hash" =~ ^[0-9a-f]{64}$ ]] || fail "--patch-hash must be a 64-digit SHA-256"
[[ "$runtime_version" =~ ^[A-Za-z0-9._+-]+$ ]] || fail "invalid --runtime-version"

package_recipe="$build_root/MSYS2-packages/msys2-runtime"
built_recipe="$build_root/runtime-package/msys2-runtime"
source_cache="$build_root/source-cache"

[[ -d "$package_recipe" ]] || fail "MSYS2 recipe not found: $package_recipe"
[[ -f "$built_recipe/PKGBUILD" ]] || fail "patched PKGBUILD not found: $built_recipe/PKGBUILD"
[[ -d "$source_cache" ]] || fail "source cache not found: $source_cache"
if ! find "$source_cache" -mindepth 1 -print -quit 2>/dev/null | grep -q .; then
  fail "source cache is empty: $source_cache (build the runtime before creating the source archive)"
fi

if [[ -z "$output" ]]; then
  short_commit="${runtime_commit:0:8}"
  output="$repo_root/build/sources/msys2-runtime-sources-${runtime_version}-${short_commit}.tar.gz"
fi
if [[ "$output" != /* ]]; then
  output="$repo_root/$output"
fi
mkdir -p "$(dirname -- "$output")"

staging="$(mktemp -d "${TMPDIR:-/tmp}/dsh-msys2-sources.XXXXXX")"
trap 'rm -rf -- "$staging"' EXIT

bundle="$staging/msys2-runtime-sources"
mkdir -p "$bundle/MSYS2-packages" "$bundle/runtime-package" "$bundle/source-cache" "$bundle/build-scripts/scripts/msys2-runtime"
cp -a -- "$package_recipe" "$bundle/MSYS2-packages/"
cp -a -- "$built_recipe" "$bundle/runtime-package/"
cp -a -- "$source_cache/." "$bundle/source-cache/"
cp -a -- "$repo_root/scripts/msys2-runtime/." "$bundle/build-scripts/scripts/msys2-runtime/"
for file in xmake.lua scripts/xmake-msys2-runtime.sh scripts/msys2_runtime.lua scripts/deploy-msys2-runtime.sh scripts/make-msys2-source-bundle.sh msys2-runtime.lock.json; do
  if [[ -f "$repo_root/$file" ]]; then
    mkdir -p "$bundle/build-scripts/$(dirname -- "$file")"
    cp -a -- "$repo_root/$file" "$bundle/build-scripts/$file"
  fi
done

cat > "$bundle/SOURCE-OFFER.md" <<EOF
# MSYS2 runtime corresponding source

This archive contains the corresponding source and build inputs for the patched
MSYS2 runtime distributed by the DSH Windows bundle.

- MSYS2 runtime version: \`$runtime_version\`
- MSYS2 runtime commit: \`$runtime_commit\`
- MSYS2-packages recipe commit: \`$packages_commit\`
- DSH patch variant: \`$patch_variant\`
- DSH patch SHA-256: \`$patch_hash\`
- Upstream recipe: https://github.com/msys2/MSYS2-packages
- Upstream runtime source: https://github.com/cygwin/cygwin

## Contents

- \`MSYS2-packages/msys2-runtime/\`: the unmodified package recipe at the pinned commit.
- \`runtime-package/msys2-runtime/\`: the generated recipe used for the build, including the DSH patch and updated PKGBUILD checksum.
- \`source-cache/\`: the upstream source downloaded by makepkg for the build.
- \`build-scripts/\`: the DSH build scripts, patches and xmake task definitions used to build the runtime.

The MSYS2 runtime and Cygwin source are licensed under GPL-3.0-or-later and
their upstream license terms. The DSH patch is distributed for use with that
source. This archive is the corresponding-source package required for
redistribution of the patched runtime binary; it is not an official MSYS2
release.

Build instructions:

1. Use an MSYS2 UCRT64 environment with the PKGBUILD dependencies and xmake.
2. Put the DSH build scripts back into a checkout of this repository (or use
   \`build-scripts/\` as a reference).
3. From the repository root run \`bash scripts/xmake-msys2-runtime.sh --release\`
   with \`msys2-runtime.lock.json\` and the sources in place.
EOF

cat > "$bundle/source-manifest.json" <<EOF
{
  "msys2RuntimeVersion": "$runtime_version",
  "msys2RuntimeCommit": "$runtime_commit",
  "msys2PackagesCommit": "$packages_commit",
  "patchVariant": "$patch_variant",
  "patchSha256": "$patch_hash"
}
EOF

tmp_output="${output}.tmp.$$"
tar -czf "$tmp_output" -C "$staging" "$(basename -- "$bundle")"
mv -- "$tmp_output" "$output"

output_dir="$(dirname -- "$output")"
output_name="$(basename -- "$output")"
(
  cd -- "$output_dir"
  sha256sum "$output_name" > "$output_name.sha256"
)

printf 'MSYS2 runtime source archive ready: %s\n' "$output"
printf 'SHA-256 file: %s.sha256\n' "$output"
