local BUILDER_URL =
    "https://raw.githubusercontent.com/nikere/Substratum/refs/heads/main/"
local STEAM_URL = "steam://rungameid/4665590"

local function detectWine()
    if os.getenv("WINEPREFIX") or os.getenv("STEAM_COMPAT_DATA_PATH") or
        os.getenv("WINELOADERNOEXEC") then return true end
    local ok, ffi = pcall(require, "ffi")
    if ok and ffi then
        pcall(function()
            ffi.cdef [[ const char *wine_get_version(void); ]]
        end)
        if pcall(function() return ffi.C.wine_get_version() end) then
            return true
        end
    end
    local f = io.open("Z:\\bin\\sh", "rb")
    if f then
        f:close();
        return true
    end
    return false
end
local HOST = (function()
    local n = love.system and love.system.getOS() or "Windows"
    if detectWine() then return "wine" end
    if n == "Linux" then return "linux" end
    if n == "OS X" then return "mac" end
    return "windows"
end)()
local POSIX = (HOST == "linux" or HOST == "mac")
local SEP = POSIX and "/" or "\\"
local function shq(s) return "'" .. (tostring(s):gsub("'", "'\\''")) .. "'" end
local function psq(s) return "'" .. (tostring(s):gsub("'", "''")) .. "'" end
local function cmdq(s) return '"' .. (tostring(s):gsub('"', "")) .. '"' end
local function toWin(p) return (p:gsub("/", "\\")) end
local function toPosix(p) return (p:gsub("\\", "/")) end
local function hostPath(p) return POSIX and toPosix(p) or toWin(p) end
local function join(a, b) return a .. SEP .. b end
local function dirOf(p)
    return (p:match(POSIX and "^(.*)/[^/]+$" or "^(.*)\\[^\\]+$"))
end
local function fileExists(p)
    local f = io.open(p, "rb");
    if f then
        f:close();
        return true
    end
    return false
end
local function bashPath(p)
    if HOST == "wine" then return '"$(winepath -u ' .. shq(p) .. ')"' end
    return shq(p)
end
local function launchBash(path)
    if POSIX then
        return "/usr/bin/env bash " .. shq(path) .. " >/dev/null 2>&1 &"
    end
    return string.format(
               'start /unix /bin/bash -c "exec /bin/bash $(winepath -u \\"$1\\")" _ %s',
               cmdq(path))
end
local GAME_MARKERS = {"apotheosisEngine.exe", "builder.ps1", "builder.sh"}
local function looksLikeGame(dir)
    if not dir then return false end
    for _, m in ipairs(GAME_MARKERS) do
        if fileExists(join(dir, m)) then return true end
    end
    return false
end
local function modulePath()
    local ok, ffi = pcall(require, "ffi")
    if not ok or not ffi then return nil end
    if ffi.os == "Windows" then
        pcall(function()
            ffi.cdef [[ uint32_t GetModuleFileNameA(void*, char*, uint32_t); ]]
        end)
        local buf = ffi.new("char[?]", 32768)
        local n = ffi.C.GetModuleFileNameA(nil, buf, 32768)
        if n > 0 then return ffi.string(buf, n) end
    else
        pcall(function()
            ffi.cdef [[ long readlink(const char*, char*, size_t); ]]
        end)
        local buf = ffi.new("char[?]", 4096)
        local n = ffi.C.readlink("/proc/self/exe", buf, 4096)
        if n > 0 then return ffi.string(buf, n) end
    end
    return nil
end
local optGameDir = nil
local function isGameDir(dir, save)
    if not dir or dir == "" then return false end
    local function norm(p) return (p:gsub("\\", "/"):gsub("/+$", "")) end
    if save and norm(dir) == norm(save) then return false end
    return fileExists(join(dir, "apotheosisEngine.exe"))
end
local function resolvePaths()
    local save = hostPath(love.filesystem.getSaveDirectory())
    local cwd = hostPath(love.filesystem.getWorkingDirectory())
    local game, exe
    if HOST == "windows" or HOST == "wine" then
        exe = hostPath(modulePath() or "")
        game = dirOf(exe)
        if not isGameDir(game, save) then
            local cwd = hostPath(love.filesystem.getWorkingDirectory())
            if isGameDir(cwd, save) then game = cwd end
        end
        if isGameDir(game, save) then
            exe = join(game, "apotheosisEngine.exe")
        end
    else
        local candidates = {}
        if optGameDir and optGameDir ~= "" then
            candidates[#candidates + 1] = hostPath(optGameDir)
        end
        local cwd = hostPath(love.filesystem.getWorkingDirectory())
        candidates[#candidates + 1] = cwd
        candidates[#candidates + 1] = join(cwd, "Apotheosis Engine")
        for _, d in ipairs(candidates) do
            if isGameDir(d, save) then
                game = d;
                break
            end
        end
        if game then exe = join(game, "apotheosisEngine.exe") end
    end
    if not isGameDir(game, save) then
        return nil,
               "apotheosisEngine.exe not found. Run the shim next to it, or set game_dir in shim.cfg."
    end
    return {
        save = save,
        game = game,
        exe = exe,
        log = join(save, "substratum_setup.log"),
        builder = join(save, HOST == "windows" and "builder.ps1" or "builder.sh"),
        runner = join(save, "run_build.sh"),
        out = (HOST == "windows") and join(save, "out") or join(game, "out")
    }
end
local state = "config" -- config | building | done | error
local optFetchGithub = false
local optSelfDestruct = true
local optLinuxNative = false
local optNoSteam = false
local autoStart = false
local optUninstall = false
local dots, timer = 0, 0
local finishCountdown, finishingTriggered = 5.0, false
local statusLine = "Configure setup options and click Start Build."
local allLines, scrollOffset, autoScroll = {}, 0, true
local logFilePath, lastReadPos = nil, 0
local thread, chan, P = nil, nil, nil
local WIN_W, WIN_H = 760, 460
local PAD = math.max(8, math.floor(WIN_W * 0.03))
local BOX_X, BOX_Y = PAD, math.floor(WIN_H * 0.14)
local LINE_H = 16
local function getBoxRect()
    local w, h = love.graphics.getDimensions()
    local boxW = w - PAD * 2
    local boxH = math.max(LINE_H + 16,
                          h - BOX_Y - math.max(44, math.floor(h * 0.12)))
    return BOX_X, BOX_Y, boxW, boxH
end
local function pointIn(px, py, rx, ry, rw, rh)
    return px >= rx and px <= rx + rw and py >= ry and py <= ry + rh
end
local function pushLogLine(line)
    line = line:gsub("[\r\n]+$", "")
    if line == "" or line:find("__SUBSTRATUM_EXIT_", 1, true) then return end
    while #line > 102 do
        table.insert(allLines, line:sub(1, 102))
        line = "  " .. line:sub(103)
    end
    table.insert(allLines, line)
    statusLine = line
    if autoScroll then
        local _, _, _, boxH = getBoxRect()
        scrollOffset = math.max(0, #allLines - math.floor((boxH - 16) / LINE_H))
    end
end
local function loadShimConfig(arg)
    local cfg = love.filesystem.read("shim.cfg")
    if cfg then
        for k, v in cfg:gmatch("([%w_]+)%s*=%s*([%w_]+)") do
            local val = (v == "true" or v == "1")
            if k == "auto" then
                autoStart = val
            elseif k == "fetch_github" then
                optFetchGithub = val
            elseif k == "self_destruct" then
                optSelfDestruct = val
            elseif k == "linux_native" then
                optLinuxNative = val
            elseif k == "no_steam" then
                optNoSteam = val
            end
        end
        local gd = cfg:match("game_dir%s*=%s*([^\r\n]+)")
        if gd then optGameDir = (gd:gsub("^%s+", ""):gsub("%s+$", "")) end
    end
    for _, a in ipairs(arg or {}) do
        if a == "--auto" or a == "--silent" then
            autoStart = true
        elseif a == "--gui" then
            autoStart = false
        elseif a == "--github" then
            optFetchGithub = true
        elseif a == "--offline" then
            optFetchGithub = false
        elseif a == "--keep" then
            optSelfDestruct = false
        elseif a == "--self-destruct" then
            optSelfDestruct = true
        elseif a == "--native" then
            optLinuxNative = true
        elseif a == "--proton" then
            optLinuxNative = false
        elseif a == "--no-steam" then
            optNoSteam = true
        elseif a == "--steam" then
            optNoSteam = false
        elseif a == "--uninstall" then
            optUninstall = true
        else
            local gd = a:match("^%-%-game%-dir=(.+)$")
            if gd then optGameDir = gd end
        end
    end
end
-- python . scarrryyy
local REPACK_PY = [=[python3 -c '
import os
exe_path = os.environ["EXE_PATH"]
game_dir = os.environ["GAME_DIR"]
data = open(exe_path, "rb").read()
eocd = data.rfind(b"PK\x05\x06")
assert eocd != -1, "No ZIP EOCD found in executable"
cd_size = int.from_bytes(data[eocd+12:eocd+16], "little")
cd_off  = int.from_bytes(data[eocd+16:eocd+20], "little")
stub = data[:(eocd - cd_size) - cd_off]
love_data = open(game_dir + "/out/Substratum/Substratum.love", "rb").read()
open(game_dir + "/out/Substratum/Substratum.exe", "wb").write(stub + love_data)
print("[DONE] Repacked Windows PE + patched .love archive.")
']=]
local function posixBuildScript(p, fetch, native)
    local L = {
        "#!/usr/bin/env bash", "set -e",
        'trap \'rc=$?; [ $rc -ne 0 ] && echo "__SUBSTRATUM_EXIT_${rc}__"\' EXIT',
        "LOG_PATH=" .. bashPath(p.log), 'exec > "$LOG_PATH" 2>&1',
        "SAVE_DIR=" .. bashPath(p.save), "GAME_DIR=" .. bashPath(p.game),
        "EXE_PATH=" .. bashPath(p.exe), 'export SAVE_DIR GAME_DIR EXE_PATH',
        'BUILDER="$SAVE_DIR/builder.sh"'
    }
    local function add(s) L[#L + 1] = s end
    if fetch then
        add('echo "[0.0s] Fetching builder.sh from GitHub..."')
        add('curl -fsSL ' .. shq(BUILDER_URL .. "builder.sh") ..
                ' -o "$BUILDER"')
    else
        add('echo "[0.0s] Using bundled local builder.sh..."')
        add(
            '[ -f "$BUILDER" ] || { echo "[ERROR] builder.sh missing in $SAVE_DIR"; exit 1; }')
    end
    add('chmod +x "$BUILDER"')
    add('cd "$GAME_DIR"')
    add((fetch and "UPDATE=1 " or "") .. '"$BUILDER" desktop')
    if not native then add(REPACK_PY) end
    add("printf '%s %s\\n' " .. shq(native and "native" or "proton") ..
            ' "$(date +%s)" > "$SAVE_DIR/substratum.stamp"')
    add('echo "__SUBSTRATUM_EXIT_0__"')
    return table.concat(L, "\n") .. "\n"
end
local function posixSwapScript(p, native, noSteam)
    local L = {
        "#!/usr/bin/env bash", "sleep 0.5", "GAME_DIR=" .. bashPath(p.game),
        "EXE_PATH=" .. bashPath(p.exe)
    }
    local function add(s) L[#L + 1] = s end
    if native then
        add('nohup "$GAME_DIR/out/Substratum/Substratum" >/dev/null 2>&1 &')
    else
        add('BUILT="$GAME_DIR/out/Substratum/Substratum.exe"')
        add('BAK="$EXE_PATH.vanilla.bak"')
        add('[ -f "$BAK" ] || cp -f "$EXE_PATH" "$BAK"')
        add('cp -f "$BUILT" "$EXE_PATH"')
        if noSteam then
            if HOST == "wine" then
                add('nohup wine "$EXE_PATH" >/dev/null 2>&1 &')
            else
                add(
                    'if command -v wine >/dev/null 2>&1; then nohup wine "$EXE_PATH" >/dev/null 2>&1 &' ..
                        ' else xdg-open ' .. shq(STEAM_URL) ..
                        ' >/dev/null 2>&1 & fi')
            end
        else
            add('xdg-open ' .. shq(STEAM_URL) .. ' >/dev/null 2>&1 &')
        end
    end
    add('rm -f "$0"')
    return table.concat(L, "\n") .. "\n"
end
local function getWinPid()
    local ok, ffi = pcall(require, "ffi")
    if ok and ffi and ffi.os == "Windows" then
        local s, pid = pcall(function()
            ffi.cdef [[ uint32_t GetCurrentProcessId(void); ]]
            return tonumber(ffi.C.GetCurrentProcessId())
        end)
        if s then return pid end
    end
    return nil
end

local function windowsBuildCmds(p, fetch)
    local fetchCmd
    if fetch then
        fetchCmd = string.format(
                       'powershell -NoProfile -WindowStyle Hidden -Command "' ..
                           '[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; ' ..
                           'Invoke-WebRequest -Uri %s -OutFile %s -UseBasicParsing" >> %s 2>&1',
                       psq(BUILDER_URL .. "builder.ps1"), psq(p.builder),
                       cmdq(p.log))
    end
    local buildCmd = string.format(
                         'powershell -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass ' ..
                             '-File %s -Target desktop -GameDir %s -OutDir %s%s >> %s 2>&1',
                         cmdq(p.builder), cmdq(p.game), cmdq(p.out),
                         fetch and " -Update" or "", cmdq(p.log))
    return fetchCmd, buildCmd
end
local function spawnDetachedWindows(cmd)
  os.execute('powershell -NoProfile -Command "Start-Process powershell -WindowStyle Hidden '
    .. '-ArgumentList ' .. cmd:gsub('"', "'") .. '"')
end
local function windowsSwapScript(p, noSteam)
  local builtDir = join(p.out, "Substratum")
  local builtExe = join(builtDir, "Substratum.exe")
  local bakExe   = p.exe .. ".vanilla.bak"
  local stamp    = join(p.save, "substratum.stamp")
  return table.concat({
    '$ErrorActionPreference = "Stop"',
    'Get-Process -Name "apotheosisEngine" -ErrorAction SilentlyContinue | Wait-Process -Timeout 15 -ErrorAction SilentlyContinue',
    'Start-Sleep -Milliseconds 300',
    string.format('if (-not (Test-Path %s)) { Copy-Item -Path %s -Destination %s -Force }', psq(bakExe), psq(p.exe), psq(bakExe)),
    string.format('Get-ChildItem -Path %s -File | Where-Object { $_.Name -notlike "Substratum*.exe" } | ForEach-Object { $dst = Join-Path %s $_.Name; if (-not (Test-Path $dst)) { Copy-Item -Path $_.FullName -Destination $dst -Force } }', psq(builtDir), psq(p.game)),
    string.format('Copy-Item -Path %s -Destination %s -Force', psq(builtExe), psq(p.exe)),
    string.format('Set-Content -Path %s -Value ("windows " + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds())', psq(stamp)),
    noSteam and ("Start-Process -FilePath " .. psq(p.exe)) or ('Start-Process "' .. STEAM_URL .. '"'),
    'Remove-Item -Path $MyInvocation.MyCommand.Path -Force -ErrorAction SilentlyContinue',
  }, "\r\n")
end

local POSIX_THREAD = [[
local scriptPath, scriptText, logPath, launchCmd, chan = ...
local f = io.open(logPath, "w"); if f then f:close() end
local sf = io.open(scriptPath, "wb")
if not sf then chan:push({ ok = false, err = "Could not write build script." }); return end
sf:write(scriptText); sf:close()
os.execute(launchCmd)
local code
while not code do
  local lf = io.open(logPath, "r")
  if lf then
    local text = lf:read("*a"); lf:close()
    code = text and text:match("__SUBSTRATUM_EXIT_(%d+)__")
  end
  if not code then require("love.timer").sleep(0.2) end
end
os.remove(scriptPath)
if tonumber(code) ~= 0 then
  chan:push({ ok = false, err = "Build failed (scroll log above for details)." })
else
  chan:push({ ok = true })
end
]]
local WIN_THREAD = [[
local fetchCmd, buildCmd, logPath, chan = ...
local f = io.open(logPath, "w"); if f then f:close() end
local function note(s)
  local lf = io.open(logPath, "a"); if lf then lf:write(s .. "\n"); lf:close() end
end
if fetchCmd then
  note("[0.0s] Fetching builder.ps1 from GitHub...")
  local ok = os.execute(fetchCmd)
  if ok ~= true and ok ~= 0 then
    chan:push({ ok = false, err = "Failed to download builder.ps1 from GitHub." }); return
  end
else
  note("[0.0s] Using bundled local builder.ps1...")
end
local ok = os.execute(buildCmd)
if ok ~= true and ok ~= 0 then
  chan:push({ ok = false, err = "builder.ps1 failed (scroll log above for details)." }); return
end
chan:push({ ok = true })
]]
-- buildswap
local function startBuild()
    if state ~= "config" then return end
    local p, err = resolvePaths()
    if not p then
        state, statusLine = "error", err;
        return
    end
    P = p
    state = "building"
    allLines, scrollOffset, lastReadPos = {}, 0, 0
    logFilePath = p.log
    chan = love.thread.newChannel()
    if HOST == "windows" then
        local fetchCmd, buildCmd = windowsBuildCmds(p, optFetchGithub)
        thread = love.thread.newThread(WIN_THREAD)
        thread:start(fetchCmd or false, buildCmd, p.log, chan)
    else
        thread = love.thread.newThread(POSIX_THREAD)
        thread:start(p.runner,
                     posixBuildScript(p, optFetchGithub, optLinuxNative), p.log,
                     launchBash(p.runner), chan)
    end
end
local function triggerSwapAndQuit()
    if finishingTriggered then return end
    finishingTriggered = true
    if optSelfDestruct and not optLinuxNative then
        love.filesystem.remove("main.lua")
        love.filesystem.remove("builder.ps1")
        love.filesystem.remove("builder.sh")
        love.filesystem.remove("shim.cfg")
    end
    local p = P or resolvePaths()
    if not p then
        love.event.quit();
        return
    end
        if HOST == "windows" then
        local ps1 = join(p.save, "swap_substratum.ps1")
        local sf = io.open(ps1, "w")
        if sf then
            sf:write(windowsSwapScript(p, optNoSteam)); sf:close()
            os.execute(string.format(
                'start "" /min powershell -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File %s',
                cmdq(ps1)
            ))
        end
    else
        local sh = join(p.save, "swap_substratum.sh")
        local sf = io.open(sh, "wb")
        if sf then
            sf:write(posixSwapScript(p, optLinuxNative, optNoSteam));
            sf:close()
            os.execute(launchBash(sh))
        end
    end
    love.event.quit()
end
local function uninstallSubstratum(restartVanilla)
    love.filesystem.remove("substratum.stamp")
    love.filesystem.remove("shim.cfg")
    love.filesystem.remove("builder.ps1")
    love.filesystem.remove("builder.sh")
    love.filesystem.remove("substratum_setup.log")
    love.filesystem.remove("main.lua")
    local p = P or resolvePaths()
    if p then
        if HOST == "windows" then
            local ps1 = join(p.save, "uninstall_substratum.ps1")
            local bak = p.exe .. ".vanilla.bak"
            local sf = io.open(ps1, "w")
            if sf then
                sf:write(table.concat({
                    'Start-Sleep -Milliseconds 500',
                    string.format(
                        'Remove-Item -Path %s -Force -ErrorAction SilentlyContinue',
                        psq(join(p.save, "main.lua"))),
                    string.format(
                        'if (Test-Path %s) { cmd.exe /c "move /Y %s %s >nul 2>&1" }',
                        psq(bak), cmdq(bak), cmdq(p.exe)),
                    restartVanilla and ('Start-Process "' .. STEAM_URL .. '"') or
                        '',
                    'Remove-Item -Path $MyInvocation.MyCommand.Path -Force -ErrorAction SilentlyContinue'
                }, "\r\n"))
                sf:close()
                local psExe =
                    "C:\\Windows\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"
                local cmdLine = string.format(
                                    '"%s" -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File %s',
                                    psExe, cmdq(ps1))
                if not spawnDetachedWindows(cmdLine, psExe) then
                    os.execute(string.format(
                                   'start /b "" "%s" -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File %s',
                                   psExe, cmdq(ps1)))
                end
                os.exit(0)
            end
        else
            local sh = join(p.save, "uninstall_substratum.sh")
            local sf = io.open(sh, "wb")
            if sf then
                sf:write(table.concat({
                    "#!/usr/bin/env bash", "sleep 1",
                    "SAVE_DIR=" .. bashPath(p.save),
                    "GAME_DIR=" .. bashPath(p.game),
                    "EXE_PATH=" .. bashPath(p.exe),
                    'rm -f "$SAVE_DIR/main.lua" "$SAVE_DIR/substratum.stamp" "$SAVE_DIR/shim.cfg" "$SAVE_DIR/builder.sh" "$SAVE_DIR/substratum_setup.log"',
                    'BAK="$EXE_PATH.vanilla.bak"',
                    'if [ -f "$BAK" ]; then mv -f "$BAK" "$EXE_PATH"; fi',
                    'rm -rf "$GAME_DIR/out"',
                    restartVanilla and
                        ('xdg-open ' .. shq(STEAM_URL) .. ' >/dev/null 2>&1 &') or
                        '', 'rm -f "$0"'
                }, "\n") .. "\n")
                sf:close()
                os.execute(launchBash(sh))
            end
        end
    end
    love.event.quit()
end
local pathErr = nil
local logPollTimer = 0
function love.load(arg)
    loadShimConfig(arg)
    P, pathErr = resolvePaths()
    if optUninstall then
        uninstallSubstratum(false)
        return
    end
    local stamp = love.filesystem.read("substratum.stamp")
    if stamp and not (arg and table.concat(arg, " "):find("--gui", 1, true)) then
        local mode = stamp:match("^(%S+)")
        if mode == "native" and P then
            local sh = join(P.save, "launch_native.sh")
            local log = join(P.save, "launch.log")
            local sf = io.open(sh, "wb")
            if sf then
                sf:write(table.concat({
                    "#!/usr/bin/env bash",
                    "exec > " .. bashPath(log) .. " 2>&1",
                    "GAME_DIR=" .. bashPath(P.game),
                    'BIN="$GAME_DIR/out/Substratum/Substratum"',
                    'echo "Launching: $BIN"',
                    'chmod +x "$BIN"',
                    'cd "$GAME_DIR/out/Substratum" || cd "$GAME_DIR"',
                    'setsid -f "$BIN" </dev/null >/dev/null 2>&1 || nohup "$BIN" </dev/null >/dev/null 2>&1 &',
                    'sleep 0.3',
                    'rm -f "$0"'
                }, "\n") .. "\n")
                sf:close()
                os.execute(launchBash(sh))
            end
            love.event.quit()
            return
        elseif optSelfDestruct then
            love.filesystem.remove("main.lua")
            love.filesystem.remove("shim.cfg")
            love.event.quit("restart")
            return
        end
    end
    if P and optSelfDestruct then
        local f = io.open(P.exe, "rb")
        if f then
            local size = f:seek("end")
            f:seek("set", math.max(0, size - 65536))
            local tail = f:read("*a")
            f:close()
            if tail and tail:find("mods/init.lua", 1, true) then
                love.filesystem.remove("main.lua")
                love.filesystem.remove("shim.cfg")
                love.event.quit("restart")
                return
            end
        end
    end
    love.window.setTitle("Substratum setup")
    love.window.setMode(WIN_W, WIN_H,
                        {resizable = true, minwidth = 560, minheight = 340})
    local builderName = (HOST == "windows") and "builder.ps1" or "builder.sh"
    if not love.filesystem.getInfo(builderName) then optFetchGithub = true end
    if autoStart then startBuild() end
end
function love.update(dt)
    timer = timer + dt
    if timer >= 0.4 then timer, dots = 0, (dots + 1) % 4 end
    if state ~= "config" and logFilePath then
        logPollTimer = logPollTimer + dt
        if logPollTimer >= 0.1 then
            logPollTimer = 0
            local lf = io.open(logFilePath, "r")
            if lf then
                lf:seek("set", lastReadPos)
                for line in lf:lines() do pushLogLine(line) end
                lastReadPos = lf:seek()
                lf:close()
            end
        end
    end
    if chan then
        local res = chan:pop()
        if res then
            chan = nil
            if res.ok then
                state, finishCountdown = "done", 5.0
                pushLogLine("[DONE] Build complete! Ready to swap and launch.")
            else
                state, statusLine = "error", res.err or "Setup failed."
            end
        end
    end
    if state == "done" then
        finishCountdown = finishCountdown - dt
        if finishCountdown <= 0 then triggerSwapAndQuit() end
    end
end
function love.wheelmoved(x, y)
    if state == "config" then return end
    local _, _, _, boxH = getBoxRect()
    local maxVisible = math.floor((boxH - 16) / LINE_H)
    local maxScroll = math.max(0, #allLines - maxVisible)
    scrollOffset = math.max(0, math.min(maxScroll, scrollOffset - y * 3))
    autoScroll = (scrollOffset >= maxScroll)
end
function love.mousepressed(mx, my, button)
    if button ~= 1 then return end
    if state == "config" then
        local cw = love.graphics.getWidth() - 88
        local posix = (HOST ~= "windows")
        if pointIn(mx, my, 44, 114, cw, 48) then
            optFetchGithub = not optFetchGithub
        elseif posix and pointIn(mx, my, 44, 174, cw, 48) then
            optLinuxNative = not optLinuxNative
        elseif pointIn(mx, my, 44, posix and 234 or 174, cw, 48) and
            not (posix and optLinuxNative) then
            optSelfDestruct = not optSelfDestruct
        else
            local btnY = posix and 306 or 254
            if pointIn(mx, my, 44, btnY, 220, 44) then
                startBuild()
            elseif pointIn(mx, my, 280, btnY, 140, 44) then
                love.event.quit()
            end
        end
    elseif state == "done" then
        triggerSwapAndQuit()
    end
end
function love.keypressed(key)
    if state == "config" then
        local posix = (HOST ~= "windows")
        if key == "1" then
            optFetchGithub = not optFetchGithub
        elseif key == "2" then
            if posix then
                optLinuxNative = not optLinuxNative
            else
                optSelfDestruct = not optSelfDestruct
            end
        elseif key == "3" and posix and not optLinuxNative then
            optSelfDestruct = not optSelfDestruct
        elseif key == "return" or key == "kpenter" or key == "space" then
            startBuild()
        elseif key == "escape" then
            love.event.quit()
        end
        return
    end
    local _, _, _, boxH = getBoxRect()
    local maxVisible = math.floor((boxH - 16) / LINE_H)
    local maxScroll = math.max(0, #allLines - maxVisible)
    if key == "up" then
        scrollOffset = math.max(0, scrollOffset - 1);
        autoScroll = false
    elseif key == "down" then
        scrollOffset = math.min(maxScroll, scrollOffset + 1)
        autoScroll = (scrollOffset >= maxScroll)
    elseif key == "pageup" then
        scrollOffset = math.max(0, scrollOffset - maxVisible);
        autoScroll = false
    elseif key == "pagedown" then
        scrollOffset = math.min(maxScroll, scrollOffset + maxVisible)
        autoScroll = (scrollOffset >= maxScroll)
    elseif state == "done" then
        triggerSwapAndQuit()
    elseif key == "c" and state == "error" then
        love.system.setClipboardText(table.concat(allLines, "\n"))
        statusLine = "Copied full log to clipboard!"
    elseif key == "escape" and state == "error" then
        love.event.quit()
    end
end
local function drawCheckbox(x, y, w, h, checked, title, subtitle, disabled)
    local mx, my = love.mouse.getPosition()
    local hover = (not disabled) and pointIn(mx, my, x, y, w, h)
    love.graphics.setColor(hover and 0.06 or 0.03, hover and 0.19 or 0.11,
                           hover and 0.22 or 0.13, disabled and 0.45 or 1)
    love.graphics.rectangle("fill", x, y, w, h)
    if disabled then
        love.graphics.setColor(0.35, 0.42, 0.44, 0.5)
    else
        love.graphics.setColor(checked and 0.91 or 0.30,
                               checked and 0.76 or 0.50,
                               checked and 0.44 or 0.54, 1)
    end
    love.graphics.rectangle("line", x, y, w, h)
    local bx, by, bs = x + 14, y + 13, 22
    love.graphics.rectangle("line", bx, by, bs, bs)
    if checked and not disabled then
        love.graphics.rectangle("fill", bx + 4, by + 4, bs - 8, bs - 8)
    end
    love.graphics.setColor(0.96, 0.93, 0.85, disabled and 0.4 or 1)
    love.graphics.print(title, bx + 34, y + 8)
    love.graphics.setColor(0.65, 0.78, 0.76, disabled and 0.4 or 1)
    love.graphics.print(subtitle, bx + 34, y + 26)
end
local function drawActionButton(x, y, w, h, label, primary)
    local mx, my = love.mouse.getPosition()
    local hover = pointIn(mx, my, x, y, w, h)
    if primary then
        love.graphics.setColor(hover and 0.96 or 0.91, hover and 0.82 or 0.76,
                               hover and 0.52 or 0.44, 1)
        love.graphics.rectangle("fill", x, y, w, h)
        love.graphics.setColor(0.04, 0.14, 0.16, 1)
    else
        love.graphics.setColor(hover and 0.08 or 0.04, hover and 0.22 or 0.14,
                               hover and 0.25 or 0.16, 1)
        love.graphics.rectangle("fill", x, y, w, h)
        love.graphics.setColor(0.85, 0.92, 0.88, 1)
        love.graphics.rectangle("line", x, y, w, h)
    end
    love.graphics.print(label, x + 20, y + 14)
end
function love.draw()
    local w, h = love.graphics.getDimensions()
    love.graphics.clear(0.04, 0.14, 0.16, 1)
    love.graphics.setColor(0.91, 0.76, 0.44, 1)
    local tag = ({
        wine = " [WINE / PROTON]",
        linux = " [LINUX]",
        mac = " [MACOS]"
    })[HOST] or " [WINDOWS]"
    love.graphics.print("SUBSTRATUM PATCHER" .. tag, 24, 20, 0, 1.3, 1.3)
    if state == "config" then
        local cw = love.graphics.getWidth() - 88
        local posix = (HOST ~= "windows")
        local builderName = posix and "builder.sh" or "builder.ps1"
        love.graphics.setColor(0.85, 0.92, 0.88, 1)
        love.graphics.print(
            "Configure how Substratum should build and install:", 44, 74)
        love.graphics.setColor(0.61, 0.91, 0.79, 0.75)
        local anchor = P and P.game or (pathErr or "game folder NOT FOUND")
        love.graphics.print("Game: " .. anchor .. "   |   Builder: save dir",
                            44, 94)
        drawCheckbox(44, 114, cw, 48, optFetchGithub, "[1] Fetch latest " ..
                         builderName .. " and loader from GitHub",
                     optFetchGithub and
                         ("ON: Downloads latest " .. builderName .. " + repo.") or
                         "OFF: Uses bundled local files (offline).")
        if posix then
            drawCheckbox(44, 174, cw, 48, optLinuxNative,
                         "[2] Build native binary instead of Proton/Wine .exe swap",
                         optLinuxNative and
                             "ON: Native Substratum in out/ (no Windows Steamworks)." or
                             "OFF: Patches apotheosisEngine.exe for Steam Proton / Wine.")
            drawCheckbox(44, 234, cw, 48,
                         optSelfDestruct and not optLinuxNative,
                         "[3] Self-destruct setup shim after build",
                         optLinuxNative and
                             "LOCKED OFF: Kept automatically to forward Steam launches to native binary." or
                             (optSelfDestruct and
                                 ("ON: Deletes main.lua & " .. builderName ..
                                     " after patching.") or
                                 "OFF: Keeps setup shim in save folder."),
                         optLinuxNative)
            drawActionButton(44, 306, 220, 44, "[ENTER] Start Build", true)
            drawActionButton(280, 306, 140, 44, "[ESC] Cancel", false)
        else
            drawCheckbox(44, 174, cw, 48, optSelfDestruct,
                         "[2] Self-destruct setup shim after build",
                         optSelfDestruct and
                             "ON: Deletes main.lua & builder.ps1 so the exe boots directly." or
                             "OFF: Keeps setup shim in save folder.")
            drawActionButton(44, 254, 220, 44, "[ENTER] Start Build", true)
            drawActionButton(280, 254, 140, 44, "[ESC] Cancel", false)
        end
        love.graphics.setColor(0.61, 0.91, 0.79, 0.8)
        love.graphics.print("Click checkboxes or press " ..
                                (posix and "1 / 2 / 3" or "1 / 2") ..
                                " to toggle, then Enter to build.", 44, h - 42)
        return
    end
    local bx, by, boxW, boxH = getBoxRect()
    love.graphics.setColor(0.02, 0.08, 0.10, 1)
    love.graphics.rectangle("fill", bx, by, boxW, boxH)
    love.graphics.setColor(0.25, 0.45, 0.48, 1)
    love.graphics.rectangle("line", bx, by, boxW, boxH)
    love.graphics.setScissor(bx + 4, by + 4, boxW - 8, boxH - 8)
    local maxVisible = math.floor((boxH - 16) / LINE_H)
    local startIdx = scrollOffset + 1
    for i = startIdx, math.min(#allLines, startIdx + maxVisible) do
        local line = allLines[i]
        if line:find("%[ERROR%]") or line:find("%[BUILD FAILED%]") then
            love.graphics.setColor(0.95, 0.40, 0.40, 1)
        elseif line:find("%[SUCCESS%]") or line:find("%[DONE%]") then
            love.graphics.setColor(0.45, 0.95, 0.65, 1)
        else
            love.graphics.setColor(0.85, 0.92, 0.88, 1)
        end
        love.graphics.print(line, bx + 12, by + 8 + (i - startIdx) * LINE_H)
    end
    love.graphics.setScissor()
    if #allLines > maxVisible then
        local trackH = boxH - 8
        local thumbH = math.max(24, trackH * (maxVisible / #allLines))
        local thumbY = by + 4 + (trackH - thumbH) *
                           (scrollOffset / math.max(1, #allLines - maxVisible))
        love.graphics.setColor(0.91, 0.76, 0.44, 0.75)
        love.graphics.rectangle("fill", bx + boxW - 8, thumbY, 4, thumbH, 2, 2)
    end
    local footY = h - 42
    if state == "building" then
        love.graphics.setColor(0.61, 0.91, 0.79, 1)
        love.graphics.print("Building patched executable" ..
                                string.rep(".", dots) ..
                                "  (Scroll: Wheel / Up & Down)", 24, footY)
    elseif state == "done" then
        love.graphics.setColor(0.45, 0.95, 0.65, 1)
        love.graphics.print(
            ("Setup complete! Launching in %ds... (any key to launch now)"):format(
                math.max(1, math.ceil(finishCountdown))), 24, footY)
    elseif state == "error" then
        love.graphics.setColor(0.95, 0.35, 0.35, 1)
        love.graphics.print(statusLine .. "  |  [C] Copy Log  |  [ESC] Exit",
                            24, footY)
    end
end
