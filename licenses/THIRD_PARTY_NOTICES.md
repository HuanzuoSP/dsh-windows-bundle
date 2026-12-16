# Third-Party Notices

DSH 雨霁 is a community Windows bundle. Each component keeps its own license;
nothing in this file replaces those terms.

## Components

- **DeepSeek Harness (DSH)** — MIT. See `LICENSES/DSH/LICENSE`. The DSH
  third-party dependency notices are included at
  `LICENSES/DSH/THIRD_PARTY_NOTICES.md`.
- **dsh-bash-ucrt64** — MIT. See `LICENSES/dsh-bash-ucrt64/LICENSE`.
- **codex-plugin-dsh** — MIT. See `LICENSES/codex-plugin-dsh/LICENSE`.
- **MSYS2 runtime / Cygwin source** — GPL-3.0-or-later. See
  `LICENSES/MSYS2-runtime/GPL-3.0-or-later.txt` and
  `LICENSES/MSYS2-runtime/SOURCE-OFFER.md`. The patched runtime binary is
  distributed together with a corresponding-source archive in the same
  release.
- **MSYS2 base packages** — each installed package retains its own license
  files under `msys2/`.
- **Electron / Chromium** — see `app/win-unpacked/LICENSE.electron.txt` and
  `app/win-unpacked/LICENSES.chromium.html`.
- **Plugin dependencies** — the installed plugin dependencies in the seeded
  profile retain their package license files under
  `data/dsh-home/profiles/desktop/node_modules`.

## External requirements

`codex-plugin-dsh` uses a separately installed Codex CLI and account. The Codex
CLI itself is not included in this bundle and remains subject to its own
license and terms.
