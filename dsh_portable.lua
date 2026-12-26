-- Own portable packaging flow for the vendored DSH Desktop tree.
-- Runs scripts/build-dsh-portable.mjs with the same pinned Node/pnpm toolchain
-- as dsh_desktop.lua, bypassing upstream package-target.ts (no installer).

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
    local check_only = option.get("check")
    local install = option.get("install")
    local skip_build = option.get("skip-build")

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

    if install and not check_only then
        run_process(process, node, {
            pnpm_cli, "--dir", dsh_root, "install", "--frozen-lockfile"
        }, {CI = "true"})
    end

    local script = path.join(project_root, "scripts", "build-dsh-portable.mjs")
    local args = {script}
    if check_only then table.insert(args, "--check") end
    if option.get("app-cast-only") then table.insert(args, "--app-cast-only") end
    if skip_build then table.insert(args, "--skip-build") end
    run_process(process, node, args)
    if check_only then
        cprint("${color.success}Build prerequisites verified.${clear}")
    elseif option.get("app-cast-only") then
        cprint("${color.success}MSVC app-cast helper build completed.${clear}")
    else
        cprint("${color.success}DSH portable directory build completed.${clear}")
    end
end
