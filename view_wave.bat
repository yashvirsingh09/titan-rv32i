@echo off
set "GTKWAVE=%USERPROFILE%\iverilog\app\gtkwave\bin\gtkwave.exe"
if not exist "%GTKWAVE%" (
    where gtkwave >nul 2>nul
    if %errorlevel% equ 0 (
        set "GTKWAVE=gtkwave"
    ) else (
        echo [ERROR] GTKWave not found!
        pause
        exit /b 1
    )
)
echo Launching GTKWave...
start "" "%GTKWAVE%" "%~dp0waveform.vcd" "%~dp0waveform.gtkw"
