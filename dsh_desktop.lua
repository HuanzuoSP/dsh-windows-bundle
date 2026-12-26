local function run_process(process, program, args, envs)
    local opt = envs and {envs = envs} or nil
    local child = process.openv(program, args, opt)
    local completed, exit_code = child:wait()
    child:close()
    if completed ~= 1 or exit_code ~= 0 then
        raise(string.format("command failed (exit %s): %s", tostring(exit_code), tostring(program)))
    end
end

function main()
    local option = import("core.base.option")
    local process = import("core.base.process")
    local install = option.get("install")
    local check_only = option.get("check")
    local dev = option.get("dev")
    local start = option.get("start")
    local package = option.get("package")
    local selected_modes = (install and 1 or 0) + (check_only and 1 or 0) + (dev and 1 or 0)
        + (start and 1 or 0) + (package and 1 or 0)
    if selected_modes > 1 then
        raise("--dev, --start, --install, --package and --check are mutually exclusive")
    end

    local project_root = os.projectdir()
    local source_override = os.getenv("DSH_SOURCE_ROOT")
    local dsh_root = (source_override and source_override ~= "")
        and path.absolute(source_override)
        or path.join(project_root, "vendor", "deepseek-harness")
    if not os.isfile(path.join(dsh_root, "package.json")) or not os.isdir(path.join(dsh_root, "apps", "desktop")) then
        raise("Local Harness source missing: " .. dsh_root .. ". Set DSH_SOURCE_ROOT or use vendor/deepseek-harness.")
    end

    local node = os.getenv("NODE_BIN")
    local pnpm_cli = os.getenv("PNPM_CLI")
    if not node or node == "" or not pnpm_cli or pnpm_cli == "" then
        raise("Node and pnpm paths are unset. Run through scripts/xmake-dsh.sh from MSYS2 UCRT64.")
    end
    if not os.isfile(pnpm_cli) then
        raise("pnpm CLI not found: " .. pnpm_cli)
    end

    local node_check = [[
        const [major, minor, patch] = process.versions.node.split(".").map(Number);
        const ok = (major === 24 && (minor > 22 || (minor === 22 && patch >= 3)))
            || major > 26 || (major === 26 && (minor > 13 || (minor === 13 && patch >= 1)));
        console.log("Node: v" + process.versions.node);
        if (!ok) { console.error("DSH requires ^24.22.3 or >=26.13.1"); process.exit(1); }
    ]]
    run_process(process, node, {"-e", node_check})

    run_process(process, node, {pnpm_cli, "--version"})
    if os.isfile(path.join(dsh_root, ".git")) or os.isdir(path.join(dsh_root, ".git")) then
        run_process(process, os.getenv("GIT_EXE") or "git.exe", {"-c", "safe.directory=" .. dsh_root, "-C", dsh_root, "rev-parse", "HEAD"})
    end

    if check_only then
        cprint("${color.success}DSH seam build prerequisites are available.${clear}")
        return
    end

    local function run_pnpm(args, envs)
        local command_args = {pnpm_cli, "--dir", dsh_root}
        for _, argument in ipairs(args) do
            table.insert(command_args, argument)
        end
        run_process(process, node, command_args, envs)
    end

    if install then
        -- Scoped to this install only: harness's install-lefthook postinstall
        -- cannot install git hooks in a worktree, and it skips itself when
        -- CI=true. Keep dev/start free of the variable so the app runtime does
        -- not run in CI mode.
        run_pnpm({"install", "--frozen-lockfile"}, {CI = "true"})
    end
    if dev then
        run_pnpm({"--filter", "@deepseek-ai/dsh-desktop", "run", "dev"})
        return
    end
    if start then
        run_pnpm({"--filter", "@deepseek-ai/dsh-desktop", "run", "start"})
        return
    end
    if package then
        -- Upstream unsigned Windows x64 installer. The command reads
        -- apps/desktop/.env.windows (or DSH_PACKAGING_CONFIG_DIR/preset), runs
        -- the full build and isolated runtime smoke itself, and needs no
        -- certificate.
        local hook = path.join(project_root, "scripts", "optional-test-policy.mjs")
        local url = "file:///" .. hook:gsub("\\", "/"):gsub("%%", "%%25"):gsub(" ", "%%20"):gsub("#", "%%23")
        run_pnpm({"run", "package:desktop:win:x64:unsigned"}, {
            NODE_OPTIONS = (os.getenv("NODE_OPTIONS") or "") .. " --import=" .. url
        })
        cprint("${color.success}Unsigned Windows x64 installer build completed.${clear}")
        return
    end
    -- Match the upstream desktop development build graph: host/Electron, client, then Web assets.
    run_pnpm({"run", "build:lib"})
    run_pnpm({"run", "build:web"})
    cprint("${color.success}DSH seam Desktop workspace build completed.${clear}")
end
