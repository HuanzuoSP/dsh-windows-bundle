function main()
    local option = import("core.base.option")
    if option.get("install") and option.get("check") then
        raise("Choose either --install or --check.")
    end
    if os.getenv("MSYSTEM") ~= "UCRT64" then
        raise("Run xmake dsh-toolchain in MSYS2 UCRT64 Bash.")
    end
    local prefix = os.getenv("MSYSTEM_PREFIX")
    local bash = prefix and path.join(prefix, "..", "usr", "bin", "bash.exe") or "bash.exe"
    if not os.isfile(bash) then bash = "bash.exe" end
    os.execv(bash, {path.join(os.scriptdir(), "dsh-toolchain.sh"), option.get("install") and "--install" or "--check"})
end
