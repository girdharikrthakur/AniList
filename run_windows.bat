@echo off
setlocal enabledelayedexpansion
title AniTrack Launcher

echo ========================================================
echo   AniTrack - Modern Material Anime Watchlist App
echo ========================================================
echo.

cd /d "%~dp0"

:: 1. Ensure Python Virtual Environment exists
if not exist "backend\.venv\Scripts\python.exe" (
    echo [1/3] Setting up Python virtual environment...
    python -m venv backend\.venv
    call backend\.venv\Scripts\activate.bat
    pip install -r backend\requirements.txt
) else (
    echo [1/3] Python environment verified.
)

:: 2. Ensure Database & Migrations
echo [2/3] Checking SQLite database and applying migrations...
cd backend
set "PYTHONPATH=%CD%"
call .venv\Scripts\activate.bat
alembic upgrade head
cd ..

:: 3. Start Backend in Background
set "EXISTING_PID="
for /f "tokens=5" %%a in ('netstat -aon ^| findstr ":8000" ^| findstr "LISTENING"') do (
    set "EXISTING_PID=%%a"
)

if defined EXISTING_PID (
    curl.exe -s -m 2 http://127.0.0.1:8000/health >nul 2>&1
    if not errorlevel 1 (
        echo [3/3] AniTrack Backend is already active and healthy on port 8000.
        set "BACKEND_ALREADY_RUNNING=1"
    ) else (
        echo [3/3] Freeing port 8000: terminating stale process PID !EXISTING_PID!
        taskkill /f /pid !EXISTING_PID! >nul 2>&1
        timeout /t 1 /nobreak >nul
        echo [3/3] Starting AniTrack Backend with SQLite [http://127.0.0.1:8000]...
        start /b "" "%~dp0backend\.venv\Scripts\uvicorn.exe" app.main:app --app-dir "%~dp0backend" --host 127.0.0.1 --port 8000
        timeout /t 2 /nobreak >nul
    )
) else (
    echo [3/3] Starting AniTrack Backend with SQLite [http://127.0.0.1:8000]...
    start /b "" "%~dp0backend\.venv\Scripts\uvicorn.exe" app.main:app --app-dir "%~dp0backend" --host 127.0.0.1 --port 8000
    timeout /t 2 /nobreak >nul
)

:: 4. Launch Flutter Windows App
echo Launching AniTrack Windows Application...
start "" "%~dp0frontend\build\windows\x64\runner\Release\anitrack.exe"

echo.
echo ========================================================
echo   AniTrack is running!
echo   Keep this window open while using AniTrack.
echo   Press any key to stop backend and exit.
echo ========================================================
pause

:: Terminate background server process if we launched it
if not defined BACKEND_ALREADY_RUNNING (
    for /f "tokens=5" %%a in ('netstat -aon ^| findstr ":8000" ^| findstr "LISTENING"') do (
        taskkill /f /pid %%a >nul 2>&1
    )
)
echo AniTrack stopped.
