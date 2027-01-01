@echo off
setlocal
cd /d "%~dp0"
rem Use Python with ziglang 0.13.0 installed.
python -m ziglang rc /fo app.res app.rc || exit /b 1
python -m ziglang cc -target x86_64-windows-gnu -municode -Wl,--subsystem,windows -U_WIN32_WINNT -DUNICODE -D_UNICODE -D_WIN32_WINNT=0x0A00 -Os -fno-exceptions -fno-rtti -nostdlib++ main.cpp app.res -o ClaudeFreezer_v1.4.2.exe -luser32 -lgdi32 -lshell32 -ladvapi32 -lole32 -luuid
