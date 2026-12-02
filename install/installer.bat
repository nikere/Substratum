@echo off
set "APPID=4665590"
set "DEST=%APPDATA%\apot01"
set "FILE=https://raw.githubusercontent.com/nikere/Substratum/refs/heads/main/install/main.lua"
if /I "%~1"=="--uninstall" goto :uninstall
if not exist "%DEST%" mkdir "%DEST%"
if exist "%~dp0main.lua" copy /Y "%~dp0main.lua" "%DEST%\main.lua" >nul & goto :extras
echo [Substratum] Fetching main.lua from GitHub...
curl.exe -fsSL "%FILE%" -o "%DEST%\main.lua"
if errorlevel 1 echo [ERROR] Download failed. & pause & exit /b 1
:extras
if exist "%~dp0builder.ps1" copy /Y "%~dp0builder.ps1" "%DEST%\builder.ps1" >nul
if exist "%~dp0shim.cfg" copy /Y "%~dp0shim.cfg" "%DEST%\shim.cfg" >nul
echo [OK] Installed Substratum shim to: %DEST%
if /I "%~1"=="--no-steam" pause & exit /b 0
set /p "RUN=Launch Apotheosis Engine via Steam now? [Y/n]: "
if /I not "%RUN%"=="n" start "" "steam://rungameid/%APPID%"
exit /b 0
:uninstall
echo [Substratum] Uninstalling shim and restoring vanilla executable...
del /F /Q "%DEST%\main.lua" "%DEST%\substratum.stamp" "%DEST%\shim.cfg" "%DEST%\builder.ps1" "%DEST%\substratum_setup.log" 2>nul
if exist "%DEST%\out" rmdir /S /Q "%DEST%\out"
powershell -NoProfile -Command "$steam=(Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath;$libs=@();if($steam){$libs+=$steam;$vdf=Join-Path $steam 'steamapps\libraryfolders.vdf';if(Test-Path $vdf){$libs+=([regex]::Matches((Get-Content $vdf -Raw),'\"path\"\s+\"([^\"]+)\"')|ForEach-Object{$_.Groups[1].Value -replace '\\\\','\'})}};$libs+='%~dp0';foreach($l in $libs){foreach($rel in @('steamapps\common\Apotheosis Engine\apotheosisEngine.exe','apotheosisEngine.exe')){$exe=Join-Path $l $rel;$bak=\"$exe.vanilla.bak\";if(Test-Path $bak){Move-Item -Path $bak -Destination $exe -Force;Write-Host \"[OK] Restored vanilla: $exe\"}}}"
pause
exit /b 0
