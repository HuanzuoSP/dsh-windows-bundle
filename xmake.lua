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
            {"i", "install", "k", nil, "Deploy the built package into the isolated MSYS2 root (DSH_MSYS2_RUNTIME_ROOT)."}
        }
    }
    on_run("scripts/msys2_runtime")
task_end()

task("dsh-portable")
    set_menu {
        usage = "xmake dsh-portable [options]",
        description = "Assemble a portable Windows x64 DSH Desktop directory without MSVC (unpacked build).",
        options = {
            {"c", "check", "k", nil, "Validate the tree, packaging environment and prebuilt sources without building."},
            {"s", "skip-build", "k", nil, "Reuse existing JS build outputs (skip the artifact build)."}
        }
    }
    on_run("dsh_portable")
task_end()
