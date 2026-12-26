local function run_process(process, program, args, envs)
    local opt = envs and {envs = envs} or nil
    local child, errors = process.openv(program, args, opt)
    if not child then
        raise(string.format("cannot start %s: %s", tostring(program), tostring(errors)))
    end
    local completed, exit_code = child:wait()
    child:close()
    if completed ~= 1 or exit_code ~= 0 then
        raise(string.format("command failed (exit %s): %s", tostring(exit_code), tostring(program)))
    end
end

local function plugin_source(project_root, plugin)
    local override = os.getenv(plugin.env)
    if override and override ~= "" then
        return path.absolute(override)
    end
    return path.join(project_root, "plugins", plugin.name)
end

function main()
    local option = import("core.base.option")
    local process = import("core.base.process")
    local check_only = option.get("check")
    local install = option.get("install")
    local project_root = os.projectdir()

    local node = os.getenv("NODE_BIN")
    local pnpm_cli = os.getenv("PNPM_CLI")
    if not node or node == "" or not pnpm_cli or pnpm_cli == "" then
        raise("Node and pnpm paths are unset. Run through scripts/xmake-dsh.sh from MSYS2 UCRT64.")
    end
    if not os.isfile(pnpm_cli) then
        raise("pnpm CLI not found: " .. pnpm_cli)
    end

    local plugins = {
        {
            name = "dsh-bash-ucrt64",
            env = "DSH_BASH_UCRT64_ROOT",
            build = false,
            typecheck = false,
            install = false,
        },
        {
            name = "codex-plugin-dsh",
            env = "CODEX_PLUGIN_DSH_ROOT",
            build = true,
            typecheck = true,
            install = true,
        },
    }
    local output_dir = path.join(project_root, "build", "plugins")
    os.mkdir(output_dir)
    local json = import("core.base.json")
    local built = {}

    for _, plugin in ipairs(plugins) do
        local source = plugin_source(project_root, plugin)
        local package_json = path.join(source, "package.json")
        if not os.isfile(package_json) then
            raise("plugin package.json not found: " .. source
                .. "\nSet " .. plugin.env .. " or place the plugin checkout in plugins/" .. plugin.name)
        end
        run_process(process, node, {
            path.join(project_root, "scripts", "sources.mjs"), "--verify-path", plugin.name, source
        })
        local package = json.loadfile(package_json)
        if type(package) ~= "table" or package.name ~= plugin.name then
            raise("plugin package name mismatch: expected " .. plugin.name .. " in " .. package_json)
        end
        if type(package.version) ~= "string" or package.version == "" then
            raise("plugin package version is missing: " .. package_json)
        end
        if check_only then
            cprint(string.format("${color.success}%s ${clear}%s (v%s)", plugin.name, source, package.version))
        else
            cprint(string.format("Building plugin %s from %s", plugin.name, source))
            if install and plugin.install then
                run_process(process, node, {
                    pnpm_cli, "--dir", source, "install", "--frozen-lockfile",
                    "--ignore-scripts", "--config.node-linker=hoisted",
                })
            end
            if plugin.typecheck then
                run_process(process, node, {pnpm_cli, "--dir", source, "run", "typecheck"})
            end
            if plugin.build then
                run_process(process, node, {pnpm_cli, "--dir", source, "run", "build"})
            end
            run_process(process, node, {
                pnpm_cli, "--dir", source, "pack", "--pack-destination", output_dir
            })
            local archive = path.join(output_dir, package.name .. "-" .. package.version .. ".tgz")
            if not os.isfile(archive) then
                raise("plugin package was not produced: " .. archive)
            end
            table.insert(built, archive)
            cprint("${color.success}Plugin package: " .. archive .. "${clear}")
        end
    end

    if not check_only then
        cprint("${color.success}Plugin build completed:${clear}")
        for _, archive in ipairs(built) do
            cprint("  " .. archive)
        end
    end
end
