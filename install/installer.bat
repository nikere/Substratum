@echo off
setlocal EnableDelayedExpansion
set "APPID=4665590"
set "DEST=%APPDATA%\apot01"
set "FILE=https://raw.githubusercontent.com/nikere/Substratum/refs/heads/main/install/main.lua"
set "NO_STEAM=0"
set "UNINSTALLY=0"
for %%A in (%*) do (
  if /I "%%~A"=="--no-steam" set "NO_STEAM=1"
  if /I "%%~A"=="--uninstall" set "UNINSTALLY=1"
)
if "%UNINSTALLY%"=="1" (
  echo [Substratum] Uninstalling shim and restoring vanilla executable...
  del /F /Q "%DEST%\main.lua" "%DEST%\substratum.stamp" "%DEST%\shim.cfg" "%DEST%\builder.ps1" "%DEST%\substratum_setup.log" 2>nul
  if exist "%DEST%\out" rmdir /S /Q "%DEST%\out"
  powershell -NoProfile -Command ^
    "$steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath; " ^
    "$libs = @(); if ($steam) { $libs += $steam; $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'; " ^
    "if (Test-Path $vdf) { $libs += ([regex]::Matches((Get-Content $vdf -Raw), '\"path\"\s+\"([^\"]+)\"') | ForEach-Object { $_.Groups.Value -replace '\\\\','\' }) } }; " ^
    "$libs += '%~dp0'; " ^
    "foreach ($l in $libs) { " ^
    "  foreach ($rel in @('steamapps\common\Apotheosis Engine\apotheosisEngine.exe', 'apotheosisEngine.exe')) { " ^
    "    $exe = Join-Path $l $rel; $bak = \"$exe.vanilla.bak\"; " ^
    "    if (Test-Path $bak) { Move-Item -Path $bak -Destination $exe -Force; Write-Host \"[OK] Restored vanilla: $exe\" } " ^
    "  } " ^
    "}"
  pause
  exit /b 0
)
if not exist "%DEST%" mkdir "%DEST%"
rem Copy bundled main.lua or download it from GitHub if run standalone
if exist "%~dp0main.lua" (
  copy /Y "%~dp0main.lua" "%DEST%\main.lua" >nul
) else (
  echo [Substratum] Fetching main.lua from GitHub...
    powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; Invoke-WebRequest -Uri '%FILE%' -OutFile '%DEST%\main.lua' -UseBasicParsing"
  if errorlevel 1 (
    echo [ ERROR ] Failed to download main.lua from GitHub.
    pause
    exit /b 1
  )
)
if exist "%~dp0builder.ps1" copy /Y "%~dp0builder.ps1" "%DEST%\builder.ps1" >nul
if exist "%~dp0shim.cfg" copy /Y "%~dp0shim.cfg" "%DEST%\shim.cfg" >nul
echo [OK] Installed Substratum shim to: %DEST%
if "%NO_STEAM%"=="0" (
  set /p "RUN=Launch Apotheosis Engine via Steam now? [Y/n]: "
  if /I "!RUN!" NEQ "n" start "" "steam://rungameid/%APPID%"
) else (
  echo Launch Apotheosis Engine to finish setup.
  pause
)
