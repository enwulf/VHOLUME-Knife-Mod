@echo off
if exist "%~dp0files\Knife.ps1" (
    start "" /min powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0files\Knife.ps1"
    exit /b
)
chcp 65001 >nul
echo Extract the whole ZIP first.
echo.
echo Сначала распакуй весь архив.
echo.
echo Press any key to close / Нажми любую клавишу, чтобы закрыть
pause >nul
exit /b 1
