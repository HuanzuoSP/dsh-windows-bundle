#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: bash scripts/seed-dsh-profile.sh --app <win-unpacked> --plugins <plugins-dir> --dsh-home <home>

Create a DSH desktop profile in <home>/profiles/desktop with the bundled plugin
packages installed and enabled. The generated profile uses relative plugin
references and resolves the bundled MSYS2 root from DSH_MSYS2_RUNTIME_ROOT at
profile load.
EOF
}

repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
app=""
plugins=""
dsh_home=""

while (($#)); do
  case "$1" in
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
    --dsh-home)
      [[ $# -ge 2 ]] || { echo "--dsh-home needs a value" >&2; exit 64; }
      dsh_home="$2"
      shift 2
      ;;
    --dsh-home=*)
      dsh_home="${1#*=}"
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

command -v cygpath >/dev/null 2>&1 || fail "cygpath is required (run from MSYS2 UCRT64 Bash)"
app="$(to_unix_path "$app")"
plugins="$(to_unix_path "$plugins")"
dsh_home="$(to_unix_path "$dsh_home")"
if [[ -n "$app" && "$app" != /* ]]; then
  app="$(cd -- "$app" && pwd)"
fi
if [[ -n "$plugins" && "$plugins" != /* ]]; then
  plugins="$(cd -- "$plugins" && pwd)"
fi
if [[ -n "$dsh_home" && "$dsh_home" != /* ]]; then
  dsh_parent="$(dirname -- "$dsh_home")"
  mkdir -p "$dsh_parent"
  dsh_home="$(cd -- "$dsh_parent" && pwd)/$(basename -- "$dsh_home")"
fi

[[ -n "$app" && -f "$app/DeepSeek Harness.exe" ]] || fail "DSH packed app not found: $app"
[[ -n "$plugins" && -d "$plugins" ]] || fail "plugin package directory not found: $plugins"
[[ -n "$dsh_home" ]] || fail "--dsh-home is required"
compgen -G "$plugins/*.tgz" >/dev/null || fail "no plugin .tgz packages found in $plugins"

profile_dir="$dsh_home/profiles/desktop"
if [[ -e "$profile_dir" ]]; then
  fail "seed profile already exists: $profile_dir"
fi
mkdir -p "$profile_dir"

cat > "$profile_dir/package.json" <<'EOF'
{
  "name": "dsh-profile-desktop",
  "private": true,
  "dependencies": {},
  "dsh": {
    "profile": {
      "bundles": [
        "@deepseek-ai/dsh-base",
        "@deepseek-ai/dsh-web-app",
        "@deepseek-ai/dsh-desktop-host"
      ]
    }
  }
}
EOF
printf '[]\n' > "$profile_dir/cordis.patch.yml"
printf '[]\n' > "$profile_dir/cordis.yml"
cat > "$profile_dir/pnpm-workspace.yaml" <<'EOF'
packages:
  - .

nodeLinker: hoisted
autoInstallPeers: false
EOF

app_exe="$app/DeepSeek Harness.exe"
cli_js="$app/resources/app.asar/dsh/node_modules/@deepseek-ai/dsh-desktop-host/lib/cli.js"
pnpm_mjs="$app/resources/runtime/primary-runtime/dependencies/pnpm/bin/pnpm.mjs"
[[ -f "$pnpm_mjs" ]] || fail "bundled pnpm not found: $pnpm_mjs"

export ELECTRON_RUN_AS_NODE=1
export DSH_HOME="$(cygpath -w "$dsh_home")"

# Let Desktop's bundled CLI install the packages and update dsh.profile.bundles.
for package in "$plugins"/*.tgz; do
  printf 'Installing plugin into seed profile: %s\n' "$package"
  "$app_exe" --expose-internals "$cli_js" plugin --profile desktop add "$(cygpath -w "$package")"
done

# Rewrite the absolute tarball paths produced by pnpm to bundle-relative paths
# and add the MSYS2 profile patch expression.
"$app_exe" "$repo_root/scripts/finalize-dsh-profile.mjs" \
  "$(cygpath -w "$profile_dir")" \
  "$(cygpath -w "$plugins")"

(cd "$profile_dir" && "$app_exe" --expose-internals "$pnpm_mjs" install --ignore-scripts)

rm -rf -- "$profile_dir/.plugin-manager"
printf 'Seeded DSH profile: %s\n' "$profile_dir"
