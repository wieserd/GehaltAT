@echo off
setlocal

cd /d "%~dp0\.."

set "PY_CMD="
if exist ".venv\Scripts\python.exe" (
    set "PY_CMD=.venv\Scripts\python.exe"
) else (
    where py >nul 2>&1
    if not errorlevel 1 (
        set "PY_CMD=py -3"
    ) else (
        where python >nul 2>&1
        if not errorlevel 1 (
            set "PY_CMD=python"
        )
    )
)

if "%PY_CMD%"=="" (
    echo Fehler: Python 3 wurde nicht gefunden.
    echo Bitte installieren Sie Python 3.11+ von https://www.python.org/downloads/
    echo und aktivieren Sie beim Installieren "Add python.exe to PATH".
    pause
    exit /b 1
)

echo Starte GehaltAT 2026 Web-App unter http://127.0.0.1:8765 ...
%PY_CMD% -m gehalt_at.server --host 127.0.0.1 --port 8765 --open %*

if errorlevel 1 (
    echo.
    echo Der Server konnte nicht gestartet werden.
    echo Stellen Sie sicher, dass die Abhaengigkeiten installiert sind:
    echo   pip install -r requirements.txt
    pause
    exit /b 1
)
