#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

XMAKE_BIN="${XMAKE_BIN:-$(command -v xmake || command -v xmake.exe || true)}"
if [[ -z "$XMAKE_BIN" && -x /ucrt64/bin/xmake ]]; then
  XMAKE_BIN="/ucrt64/bin/xmake"
fi
if [[ -z "$XMAKE_BIN" && -n "${USERPROFILE:-}" ]] && command -v cygpath >/dev/null 2>&1; then
  USERPROFILE_UNIX="$(cygpath -u "$USERPROFILE")"
  if [[ -x "$USERPROFILE_UNIX/xmake/xmake.exe" ]]; then
    XMAKE_BIN="$USERPROFILE_UNIX/xmake/xmake.exe"
  fi
fi
if [[ "${1:-}" == dsh-toolchain ]]; then
  shift
  exec bash "$PROJECT_ROOT/scripts/dsh-toolchain.sh" "$@"
fi
if [[ -z "$XMAKE_BIN" ]]; then
  echo "xmake was not found. Install it or set XMAKE_BIN." >&2
  exit 1
fi
export XMAKE_BIN
command -v cygpath >/dev/null 2>&1 || { echo "cygpath is required in the UCRT64 shell." >&2; exit 1; }

# Pass a native path across Bash -> xmake -> Windows Node, independently of pnpm.
if [[ "${1:-}" == dsh-portable ]]; then
  prefix="${DSH_MINGW_PREFIX:-}"
  if [[ -z "$prefix" ]]; then
    case "${MSYSTEM:-}" in
      UCRT64) prefix=/ucrt64 ;;
      MINGW64) prefix=/mingw64 ;;
    esac
  fi
  if [[ -n "$prefix" ]]; then
    DSH_MINGW_PREFIX="$(cygpath -aw "$prefix")"
    export DSH_MINGW_PREFIX
  fi
fi

# Only desktop builds need a local Harness tree.
DSH_SOURCE_ROOT_UNIX=""
if [[ "${1:-}" == dsh-desktop || "${1:-}" == dsh-portable ]]; then
  if [[ -n "${DSH_SOURCE_ROOT:-}" ]]; then
    DSH_SOURCE="$DSH_SOURCE_ROOT"
  else
    DSH_SOURCE=""
    for candidate in \
      "$PROJECT_ROOT/vendor/deepseek-harness" \
      "$PROJECT_ROOT/vendor/deepseek-harness-seam"; do
      if [[ -f "$candidate/package.json" ]]; then
        DSH_SOURCE="$candidate"
        break
      fi
    done
  fi
  if [[ "$DSH_SOURCE" =~ ^[A-Za-z]:[\\/] ]]; then
    DSH_SOURCE="$(cygpath -u "$DSH_SOURCE")"
  fi
  if [[ -z "$DSH_SOURCE" || ! -f "$DSH_SOURCE/package.json" || ! -d "$DSH_SOURCE/apps/desktop" ]]; then
    echo "Local Harness source missing. Set DSH_SOURCE_ROOT or use vendor/deepseek-harness." >&2
    exit 1
  fi
  DSH_SOURCE_ROOT_UNIX="$(cd -- "$DSH_SOURCE" && pwd)"
  DSH_ROOT_WIN="$(cygpath -w "$DSH_SOURCE_ROOT_UNIX")"
  export DSH_SOURCE_ROOT="$DSH_ROOT_WIN"

  if [[ ! "${GIT_CONFIG_COUNT:-0}" =~ ^[0-9]+$ ]]; then
    echo "GIT_CONFIG_COUNT must be a nonnegative integer." >&2
    exit 1
  fi
  git_config_index=$((10#${GIT_CONFIG_COUNT:-0}))
  printf -v "GIT_CONFIG_KEY_${git_config_index}" '%s' 'safe.directory'
  printf -v "GIT_CONFIG_VALUE_${git_config_index}" '%s' "$DSH_ROOT_WIN"
  export "GIT_CONFIG_KEY_${git_config_index}" "GIT_CONFIG_VALUE_${git_config_index}"
  export GIT_CONFIG_COUNT=$((git_config_index + 1))
fi

# A public checkout may be cloned without submodules. Initialize missing
# plugin sources as needed so `dsh-plugins` works without an extra manual step.
if [[ "${1:-}" == dsh-plugins ]] && git -C "$PROJECT_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
  for submodule_path in plugins/dsh-bash-ucrt64 plugins/codex-plugin-dsh; do
    if [[ "$submodule_path" == plugins/dsh-bash-ucrt64 && -n "${DSH_BASH_UCRT64_ROOT:-}" ]] ||
       [[ "$submodule_path" == plugins/codex-plugin-dsh && -n "${CODEX_PLUGIN_DSH_ROOT:-}" ]]; then
      continue
    fi
    if [[ ! -f "$PROJECT_ROOT/$submodule_path/package.json" ]]; then
      printf 'Initializing %s from GitHub.\n' "$submodule_path"
      git -C "$PROJECT_ROOT" submodule update --init --depth 1 -- "$submodule_path"
    fi
  done
fi

is_supported_node() {
  "$1" -e 'const [major, minor, patch] = process.versions.node.split(".").map(Number); const ok = (major === 24 && (minor > 22 || (minor === 22 && patch >= 3))) || major > 26 || (major === 26 && (minor > 13 || (minor === 13 && patch >= 1))); process.exit(ok ? 0 : 1)'
}

NODE_CMD=""
if [[ -n "${NODE_BIN:-}" ]] && is_supported_node "$NODE_BIN"; then
  NODE_CMD="$NODE_BIN"
fi
if [[ -z "$NODE_CMD" ]]; then
  while IFS= read -r candidate; do
    if [[ -x "$candidate" ]] && is_supported_node "$candidate"; then
      NODE_CMD="$candidate"
      break
    fi
  done < <(type -a -p node 2>/dev/null || true)
fi
if [[ -z "$NODE_CMD" ]]; then
  USERPROFILE_UNIX=""
  if [[ -n "${USERPROFILE:-}" ]]; then
    USERPROFILE_UNIX="$(cygpath -u "$USERPROFILE")"
  fi
  for candidate in \
    "$USERPROFILE_UNIX/AppData/Local/Programs/nodejs/node.exe" \
    "$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node.exe" \
    "$USERPROFILE_UNIX/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/bin/node.exe"; do
    if [[ -n "$candidate" && -x "$candidate" ]] && is_supported_node "$candidate"; then
      NODE_CMD="$candidate"
      break
    fi
  done
fi
if [[ -z "$NODE_CMD" ]] || ! is_supported_node "$NODE_CMD"; then
  echo "DSH requires Node ^24.22.3 or >=26.13.1." >&2
  exit 1
fi
export NODE_BIN="$("$NODE_CMD" -p 'process.execPath')"
export NODE_BIN_UNIX="$(cygpath -u "$NODE_BIN")"

# Node's Windows builds fail uv_os_get_passwd on some managed accounts.
# DSH's tsx bootstrap calls os.userInfo() to name a temporary directory; apply
# a narrow fallback only when that API fails.
NODE_COMPAT_SHIM="$PROJECT_ROOT/scripts/node-userinfo-fallback.cjs"
export NODE_OPTIONS="${NODE_OPTIONS:+$NODE_OPTIONS }--require=$(cygpath -w "$NODE_COMPAT_SHIM")"

if [[ -n "${HTTPS_PROXY:-}${https_proxy:-}${HTTP_PROXY:-}${http_proxy:-}" ]]; then
  export NODE_USE_ENV_PROXY=1
fi

export XMAKE_GLOBALDIR="${XMAKE_GLOBALDIR:-$PROJECT_ROOT/tmp/xmake-global}"
export XMAKE_CONFIGDIR="${XMAKE_CONFIGDIR:-$PROJECT_ROOT/tmp/xmake-config}"
export XMAKE_TMPDIR="${XMAKE_TMPDIR:-$PROJECT_ROOT/tmp/xmake-tmp}"
export XMAKE_STATS=false
mkdir -p "$PROJECT_ROOT/tmp/os-tmp"
PROJECT_TMP_WIN="$(cygpath -w "$PROJECT_ROOT/tmp/os-tmp")"
export TEMP="$PROJECT_TMP_WIN"
export TMP="$PROJECT_TMP_WIN"

if [[ -z "${DSH_HOME:-}" ]]; then
  export DSH_HOME="$(cygpath -w "$PROJECT_ROOT/tmp/dsh-home")"
fi
DSH_HOME_UNIX="$(cygpath -u "$DSH_HOME")"
mkdir -p "$DSH_HOME_UNIX"

PNPM_CLI_FOUND=""
for candidate in \
  "${PNPM_CLI:-}" \
  "/ucrt64/lib/node_modules/pnpm/bin/pnpm.mjs" \
  "${MSYSTEM_PREFIX:-}/lib/node_modules/pnpm/bin/pnpm.mjs" \
  "${DSH_SOURCE_ROOT_UNIX:+$DSH_SOURCE_ROOT_UNIX/node_modules/pnpm/bin/pnpm.mjs}" \
  "$PROJECT_ROOT/vendor/deepseek-harness/node_modules/pnpm/bin/pnpm.mjs" \
  "$PROJECT_ROOT/vendor/deepseek-harness-seam/node_modules/pnpm/bin/pnpm.mjs" \
  "$PROJECT_ROOT/node_modules/pnpm/bin/pnpm.mjs"; do
  if [[ -n "$candidate" && -f "$candidate" ]]; then
    PNPM_CLI_FOUND="$candidate"
    break
  fi
done
if [[ -z "$PNPM_CLI_FOUND" ]]; then
  echo "pnpm CLI was not found. Set PNPM_CLI to pnpm/bin/pnpm.mjs." >&2
  exit 1
fi
if [[ "$PNPM_CLI_FOUND" =~ ^[A-Za-z]:[\\/] ]]; then
  PNPM_CLI_FOUND="$(cygpath -u "$PNPM_CLI_FOUND")"
fi
export PNPM_CLI="$(cygpath -w "$PNPM_CLI_FOUND")"
export PNPM_CLI_UNIX="$PNPM_CLI_FOUND"

SHIM_DIR="$PROJECT_ROOT/tmp/pnpm-shim"
mkdir -p "$SHIM_DIR"
cat > "$SHIM_DIR/pnpm" <<EOF
#!/usr/bin/env bash
exec "$NODE_BIN_UNIX" "$PNPM_CLI_UNIX" "\$@"
EOF
if command -v chmod >/dev/null 2>&1; then
  chmod +x "$SHIM_DIR/pnpm"
fi
printf '@echo off\r\n"%s" "%s" %%*\r\n' "$NODE_BIN" "$PNPM_CLI" > "$SHIM_DIR/pnpm.cmd"

# Verify with the shell's Git before changing PATH (MSYS symlink semantics).
if [[ -z "${DSH_SOURCE_GIT:-}" ]] && command -v git >/dev/null; then
  export DSH_SOURCE_GIT="$(cygpath -aw "$(command -v git)")"
fi
GIT_BIN=""
if [[ -n "${PROGRAMFILES:-}" ]]; then
  GIT_BIN="$(cygpath -u "$PROGRAMFILES")/Git/cmd"
  if [[ ! -x "$GIT_BIN/git.exe" ]]; then GIT_BIN=""; fi
fi
GIT_EXE=""
if [[ -n "$GIT_BIN" ]]; then
  GIT_EXE="$(cygpath -w "$GIT_BIN/git.exe")"
elif command -v git >/dev/null 2>&1; then
  GIT_EXE="$(cygpath -w "$(command -v git)")"
fi
if [[ -z "$GIT_EXE" ]]; then
  echo "git was not found. Install Git for Windows or add git to PATH." >&2
  exit 1
fi
export GIT_EXE
if [[ -n "$GIT_BIN" ]]; then
  export PATH="$SHIM_DIR:$GIT_BIN:$PATH"
else
  export PATH="$SHIM_DIR:$PATH"
fi
export PATH="$(dirname "$NODE_BIN_UNIX"):$PATH"

cd "$PROJECT_ROOT"
exec "$XMAKE_BIN" "$@"
