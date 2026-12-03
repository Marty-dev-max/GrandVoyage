@echo off
REM Double-click when the Rojo button is gone from Roblox Studio: reinstalls the Rojo plugin, then starts Rojo.
cd /d "%~dp0"
echo Close Roblox Studio completely first, then press a key.
pause
echo.
echo Studio plugins on this PC before the fix:
dir /b "%LOCALAPPDATA%\Roblox\Plugins" 2>nul
REM serve.bat reinstalls the plugin when this file is missing
del /q "%LOCALAPPDATA%\Roblox\Plugins\RojoManagedPlugin.rbxm" 2>nul
call "%~dp0serve.bat"
