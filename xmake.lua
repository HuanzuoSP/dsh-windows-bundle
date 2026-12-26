task("dsh-toolchain")
    set_menu {
        usage = "xmake dsh-toolchain [--check | --install]",
        description = "Check or install UCRT64 GCC, binutils and the Windows .NET SDK.",
        options = {
            {"c", "check", "k", nil, "Check installed tools without making changes (default)."},
            {"i", "install", "k", nil, "Install missing tools with pacman and WinGet."}
        }
    }
    on_run("scripts/dsh_toolchain")
task_end()

task("dsh-desktop")
    set_menu {
        usage = "xmake dsh-desktop [options]",
        description = "Build or launch the DSH seam (dsh-provider-seam) Desktop workspace with the pinned Node/pnpm toolchain.",
        options = {
            {"i", "install", "k", nil, "Install frozen workspace dependencies before building."},
            {"c", "check", "k", nil, "Check Node, pnpm and Git without building."},
            {"d", "dev", "k", nil, "Run the upstream Desktop development build and launch it."},
            {"s", "start", "k", nil, "Launch the Desktop app using existing build artifacts."},
            {"p", "package", "k", nil, "Build the unsigned Windows x64 Desktop installer."}
        }
    }
    on_run("dsh_desktop")
task_end()

task("msys2-runtime")
    set_menu {
        usage = "xmake msys2-runtime [options]",
        description = "Build the DSH private-object-namespace MSYS2 runtime package.",
        options = {
            {"c", "check", "k", nil, "Check the UCRT64/MSYS runtime build toolchain without building."},
            {"i", "install", "k", nil, "Deploy the built package into the isolated MSYS2 root (DSH_MSYS2_RUNTIME_ROOT)."},
            {"r", "release", "k", nil, "Build from the pinned msys2-runtime.lock.json and create the corresponding-source archive."},
            {"u", "update-lock", "k", nil, "Build rolling upstream sources and rewrite msys2-runtime.lock.json after success."}
        }
    }
    on_run("scripts/msys2_runtime")
task_end()

task("dsh-portable")
    set_menu {
        usage = "xmake dsh-portable [options]",
        description = "Assemble a portable Windows x64 DSH Desktop directory with optional MSVC app-cast compilation.",
        options = {
            {"c", "check", "k", nil, "Validate the tree, packaging environment and prebuilt sources without building."},
            {"i", "install", "k", nil, "Install frozen workspace dependencies before building."},
            {nil, "app-cast-only", "k", nil, "Compile only app-cast from source with MSVC x64."},
            {"s", "skip-build", "k", nil, "Reuse existing JS build outputs (skip the artifact build)."}
        }
    }
    on_run("dsh_portable")
task_end()

task("dsh-plugins")
    set_menu {
        usage = "xmake dsh-plugins [options]",
        description = "Build the bundled DSH plugin packages into build/plugins.",
        options = {
            {"c", "check", "k", nil, "Validate plugin sources and package metadata without building."},
            {"i", "install", "k", nil, "Install frozen plugin build dependencies before packaging."}
        }
    }
    on_run("scripts/dsh_plugins")
task_end()

task("codex-cli")
    set_menu {
        usage = "xmake codex-cli",
        description = "Build patched Codex CLI from the local dsh/context-window-model-list checkout.",
        options = {}
    }
    on_run("scripts/build_codex_cli")
task_end()
