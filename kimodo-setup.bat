@echo off
REM ONE-TIME setup of Kimodo (NVIDIA text-to-motion AI) on this PC, for kimodo-gen.bat.
REM Needs: an NVIDIA RTX card + driver, git, internet, about 40 GB of free disk (AI models), a Hugging Face account.
REM Installs nothing system-wide: Python + packages go into %LOCALAPPDATA%\GV-kimodo (delete that folder to undo).
setlocal
cd /d "%~dp0"
set "KD=%LOCALAPPDATA%\GV-kimodo"
set "PY=%KD%\venv\Scripts\python.exe"

where nvidia-smi >nul 2>nul
if errorlevel 1 (
  echo No NVIDIA driver found ^(nvidia-smi^). Install the latest GeForce driver first, then run this again.
  goto fail
)
nvidia-smi --query-gpu=name,memory.total --format=csv,noheader
where git >nul 2>nul
if errorlevel 1 (
  echo Git is not installed ^(update.bat needs it too^). Install Git for Windows, then run this again.
  goto fail
)

REM uv = a small tool that downloads Python and the packages (no Python install needed)
where uv >nul 2>nul
if not errorlevel 1 goto haveuv
if exist "%USERPROFILE%\.local\bin\uv.exe" goto adduv
echo Downloading uv (Python package tool, about 20 MB)...
powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://astral.sh/uv/install.ps1 | iex"
:adduv
set "PATH=%USERPROFILE%\.local\bin;%PATH%"
where uv >nul 2>nul
if errorlevel 1 (
  echo Could not install uv. Send a screenshot of this window.
  goto fail
)
:haveuv

echo.
echo [1/4] Getting Kimodo from GitHub...
if exist "%KD%\kimodo\.git" (
  git -C "%KD%\kimodo" pull --ff-only
) else (
  git clone --depth 1 https://github.com/nv-tlabs/kimodo.git "%KD%\kimodo"
)
if errorlevel 1 goto fail

echo.
echo [2/4] Python 3.11 environment...
if not exist "%PY%" uv venv --python 3.11 "%KD%\venv"
if errorlevel 1 goto fail

echo.
echo [3/4] PyTorch with CUDA (about 3 GB, works on RTX 20xx to 50xx)...
uv pip install --python "%PY%" torch --index-url https://download.pytorch.org/whl/cu128
if errorlevel 1 goto fail
REM SKIP_MOTION_CORRECTION: skips a C++ part that needs Visual Studio; we always generate with --no-postprocess
set SKIP_MOTION_CORRECTION_IN_SETUP=1
uv pip install --python "%PY%" -e "%KD%\kimodo"
if errorlevel 1 goto fail
"%PY%" -c "import torch; print('CUDA OK:', torch.cuda.get_device_name(0)) if torch.cuda.is_available() else print('WARNING: PyTorch does not see the GPU')"

echo.
echo [4/4] Hugging Face login. Kimodo reads prompts with Meta's Llama 3 model, which needs a free account:
echo   1. Make an account at https://huggingface.co/join
echo   2. Open https://huggingface.co/meta-llama/Meta-Llama-3-8B-Instruct and accept the license
echo      (approval usually takes minutes, sometimes a few hours: the e-mail says when)
echo   3. Make a token at https://huggingface.co/settings/tokens (type "Read") and paste it below
echo      (the token is saved on this PC only; pasting shows nothing, that is normal)
echo.
"%PY%" -c "from huggingface_hub import login; login()"
if errorlevel 1 goto fail

echo.
echo Setup done. Now run kimodo-gen.bat (the first run downloads the AI models, about 20 GB, once).
pause
exit /b 0

:fail
echo.
echo Setup stopped. Send a screenshot of this window.
pause
exit /b 1
