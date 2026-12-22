function main()
    local script = path.join(os.scriptdir(), "build-codex-cli.sh")
    local bash = os.getenv("BASH") or "bash"
    os.execv(bash, {script})
end
