@echo off
REM Make an animation from a sentence with Kimodo (run kimodo-setup.bat once first).
REM Double-click and answer the questions, or:
REM   kimodo-gen.bat <ClipName> "<what the body does, in English>" [seconds] [converter options]
REM   kimodo-gen.bat Brawler_Jab "A boxer in a guard stance throws one fast left jab and returns to guard." 1.5 --speed 1.4 --amp 1.2
REM Same ClipName as an existing clip (e.g. Brawler_Jab) = it replaces that clip in STUDIO for a preview
REM (Dev tab > Animation Check > Kimodo Previews has a button per clip). A new name only shows there.
REM Output: kimodo-out\<ClipName>.npz (the motion) + src\shared\Config\AnimClipsLocal.lua (the clip, synced by Rojo).
REM Converter options (tools\kimodo_to_clip.py): --speed K  --amp K  --start S --end S  --strike S, auto or none
REM   --upper (arms + torso only)  --loop  --root keep  --face DEG
setlocal EnableDelayedExpansion
cd /d "%~dp0"
set "KD=%LOCALAPPDATA%\GV-kimodo"
set "PY=%KD%\venv\Scripts\python.exe"
if not exist "%PY%" (
  echo Kimodo is not set up on this PC yet: run kimodo-setup.bat first.
  pause
  exit /b 1
)

set "NAME=%~1"
set "PROMPT=%~2"
set "SEC=%~3"
set "OPTS="
if "%NAME%"=="" (
  echo Clip name, letters/digits/_ only ^(e.g. Brawler_Jab, or a new name like Test_Kick^):
  set /p "NAME=> "
  echo What should the body do? One or two sentences in English, start to finish:
  set /p "PROMPT=> "
  echo How many seconds ^(Enter = 2^):
  set /p "SEC=> "
  echo Converter options ^(Enter = none, e.g. --speed 1.4 --amp 1.2^):
  set /p "OPTS=> "
  goto run
)
REM everything after the 3rd argument goes to the converter
shift & shift & shift
:args
if "%~1"=="" goto run
set "OPTS=!OPTS! %1"
shift
goto args
:run
if "%SEC%"=="" set SEC=2
if "%NAME%"=="" goto usage
if "%PROMPT%"=="" goto usage

REM cards under 16 GB: read the prompt on the CPU (slower, needs ~20 GB of RAM) so the motion model fits the GPU
set VRAM=0
for /f "tokens=1" %%m in ('nvidia-smi --query-gpu=memory.total --format=csv^,noheader^,nounits') do if !VRAM!==0 set VRAM=%%m
if !VRAM! LSS 16000 set TEXT_ENCODER_DEVICE=cpu

if not exist kimodo-out mkdir kimodo-out
echo.
echo Generating "%NAME%" (%SEC% s): %PROMPT%
echo (the first time this downloads the AI models: be patient)
"%PY%" -m kimodo.scripts.generate "%PROMPT%" --duration %SEC% --no-postprocess --output "kimodo-out\%NAME%"
if errorlevel 1 goto fail
if not exist "kimodo-out\%NAME%.npz" (
  echo Kimodo finished but kimodo-out\%NAME%.npz is missing.
  goto fail
)
echo.
"%PY%" tools\kimodo_to_clip.py "kimodo-out\%NAME%.npz" --name %NAME% %OPTS%
if errorlevel 1 goto fail
echo.
echo Done. In Studio press Stop then Play (Rojo must be Connected), then Dev tab ^> Animation Check ^> Kimodo Previews.
echo Not right? Run again: every run makes a new motion. Only the speed/size wrong? Re-convert without the AI:
echo   "%PY%" tools\kimodo_to_clip.py kimodo-out\%NAME%.npz --name %NAME% --speed 1.5 --amp 1.2
echo Happy with it: send kimodo-out\%NAME%.npz and %NAME%.args.json to Claude to put it in the game.
pause
exit /b 0

:usage
echo Need a clip name and a sentence. See the top of this file for examples.
pause
exit /b 1

:fail
echo.
echo Something went wrong. Send a screenshot of this window.
pause
exit /b 1
