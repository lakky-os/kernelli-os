@echo off
rem ============================================================
rem  Kernelli OS — сборка на Windows через WSL2 (Ubuntu).
rem  Скрипт сам поставит WSL2+Ubuntu при первом запуске,
rem  установит зависимости и запустит make внутри WSL.
rem
rem  Использование: запустите build-kernelli.bat из папки kernelli-os.
rem  Альтернатива без WSL: Docker (см. Dockerfile в корне репозитория).
rem ============================================================
setlocal enabledelayedexpansion

echo === Kernelli OS build for Windows (WSL2) ===

where wsl >nul 2>nul
if errorlevel 1 (
  echo WSL не найден. Устанавливаю WSL2+Ubuntu (нужен перезапуск после установки^)...
  wsl --install -d Ubuntu
  echo.
  echo ПЕРЕЗАГРУЗИТЕ Windows и запустите build-kernelli.bat снова.
  pause
  exit /b 0
)

wsl -l -v 2>nul | findstr /i Ubuntu >nul
if errorlevel 1 (
  echo Ubuntu не найден в WSL. Устанавливаю...
  wsl --install -d Ubuntu --no-launch
)

for /f "delims=" %%i in ('wsl wslpath -a "%~dp0"') do set REPO=%%i

echo Репозиторий в WSL: %REPO%
echo.
echo === Шаг 1/3: зависимости хоста ===
wsl -d Ubuntu -e bash -lc "sudo apt-get update -y && sudo apt-get install -y build-essential python3 python3-pil dpkg-dev curl ca-certificates file xz-utils zstd cpio mtools qemu-system-x86"
if errorlevel 1 (echo ОШИБКА установки зависимостей & pause & exit /b 1)

echo === Шаг 2/3: deb-кеш Debian trixie (~700 МБ^) ===
wsl -d Ubuntu -e bash -lc "cd '%REPO%' && make fetch"
if errorlevel 1 (echo ОШИБКА fetch & pause & exit /b 1)

echo === Шаг 3/3: сборка ISO ===
wsl -d Ubuntu -e bash -lc "cd '%REPO%' && make"
if errorlevel 1 (echo ОШИБКА сборки & pause & exit /b 1)

echo.
echo === ГОТОВО ===
echo ISO лежит в папке build внутри репозитория: icelive.iso
echo Открыть в проводнике: \\wsl$\Ubuntu%REPO:\=/%build
wsl -d Ubuntu -e bash -lc "ls -la '%REPO%/build/icelive.iso'"
pause
