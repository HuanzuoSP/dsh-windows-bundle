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
