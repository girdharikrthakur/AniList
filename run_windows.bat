@echo off
setlocal enabledelayedexpansion
title AniTrack LAN Server Launcher

echo ========================================================
echo   AniTrack - Multi-Server Local Network Launcher
echo ========================================================
echo.

cd /d "%~dp0"
set "ROOT_DIR=%CD%"

:: Parse optional CLI flags
set "LAUNCH_DESKTOP=1"
set "PREBUILT_WEB=0"
:parse_args
if "%~1"=="" goto :args_done
if /i "%~1"=="--servers-only" set "LAUNCH_DESKTOP=0"
if /i "%~1"=="--no-desktop" set "LAUNCH_DESKTOP=0"
if /i "%~1"=="--prebuilt-web" set "PREBUILT_WEB=1"
if /i "%~1"=="--static-web" set "PREBUILT_WEB=1"
if /i "%~1"=="--help" goto :show_help
if /i "%~1"=="-h" goto :show_help
shift
goto :parse_args

:show_help
echo Usage: run_windows.bat [options]
echo   --servers-only   Start all servers open to LAN without launching anitrack.exe
echo   --prebuilt-web   Serve frontend\build\web statically instead of flutter run
echo   -h, --help       Show this help message
exit /b 0

:args_done
where powershell >nul 2>&1
if errorlevel 1 (
    echo [ERROR] PowerShell is required for dynamic port auditing and LAN detection.
    pause
    exit /b 1
)

:: 1. Verify Python Virtual Environment & Backend dependencies
if not exist "%ROOT_DIR%\backend\.venv\Scripts\python.exe" (
    echo [1/6] Setting up Python virtual environment...
    python -m venv "%ROOT_DIR%\backend\.venv"
    if errorlevel 1 (
        echo [ERROR] Failed to create Python virtual environment.
        pause
        exit /b 1
    )
    call "%ROOT_DIR%\backend\.venv\Scripts\activate.bat"
    pip install -r "%ROOT_DIR%\backend\requirements.txt"
    if errorlevel 1 (
        echo [ERROR] Failed to install backend requirements.
        pause
        exit /b 1
    )
) else (
    echo [1/6] Python environment verified.
)

:: 2. Apply SQLite/DB Migrations
echo [2/6] Applying database migrations...
pushd "%ROOT_DIR%\backend"
set "PYTHONPATH=%CD%"
call "%ROOT_DIR%\backend\.venv\Scripts\activate.bat"
alembic upgrade head
if errorlevel 1 (
    echo [ERROR] Alembic database migration failed.
    popd
    pause
    exit /b 1
)
popd

:: 3. Verify Admin Web dependencies
set "ADMIN_AVAILABLE=0"
if exist "%ROOT_DIR%\admin-web\node_modules\.bin\vite.cmd" (
    set "ADMIN_AVAILABLE=1"
    echo [3/6] Admin Web dependencies verified.
) else (
    where npm >nul 2>&1
    if not errorlevel 1 (
        echo [3/6] Installing Admin Web dependencies...
        pushd "%ROOT_DIR%\admin-web"
        call npm install
        if not errorlevel 1 set "ADMIN_AVAILABLE=1"
        popd
    ) else (
        echo [3/6] [WARN] npm not found; skipping Vite dev server ^(built /admin still served by Backend if present^).
    )
)

:: 4. Detect primary LAN IPv4 address
set "LAN_IP=127.0.0.1"
for /f "usebackq delims=" %%i in (`powershell -NoProfile -ExecutionPolicy Bypass -Command "$idx = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric,InterfaceMetric | Select-Object -First 1 -ExpandProperty InterfaceIndex; $ip = if ($idx) { Get-NetIPAddress -InterfaceIndex $idx -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' -and $_.AddressState -eq 'Preferred' } | Select-Object -First 1 -ExpandProperty IPAddress }; if (-not $ip) { $ip = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' -and $_.AddressState -eq 'Preferred' -and $_.InterfaceAlias -notmatch '(vEthernet|VMware|VirtualBox|WSL|Loopback|Hyper-V|Docker)' } | Sort-Object InterfaceMetric | Select-Object -First 1 -ExpandProperty IPAddress }; if ($ip) { $ip } else { '127.0.0.1' }"`) do set "LAN_IP=%%i"
echo [4/6] Detected primary LAN IPv4: !LAN_IP!

:: 5. Pre-run Port Availability Audit & Dynamic Allocation
echo [5/6] Auditing port availability...
call :find_free_port 8000 BACKEND_PORT ""
if not "!BACKEND_PORT!"=="8000" echo     [PORT] Port 8000 occupied; Backend will bind to port !BACKEND_PORT! on 0.0.0.0.

set "AVOID_PORTS=!BACKEND_PORT!"
if "!ADMIN_AVAILABLE!"=="1" (
    call :find_free_port 3000 ADMIN_PORT "!AVOID_PORTS!"
    if not "!ADMIN_PORT!"=="3000" echo     [PORT] Port 3000 occupied; Admin Web will bind to port !ADMIN_PORT! on 0.0.0.0.
    set "AVOID_PORTS=!AVOID_PORTS!,!ADMIN_PORT!"
)

call :find_free_port 8080 WEB_PORT "!AVOID_PORTS!"
if not "!WEB_PORT!"=="8080" echo     [PORT] Port 8080 occupied; Flutter Web will bind to port !WEB_PORT! on 0.0.0.0.

:: 6. Launch all servers bound to 0.0.0.0 (open to local network)
echo [6/6] Starting servers open to local network ^(0.0.0.0^)...
set "BACKEND_PID="
set "ADMIN_PID="
set "WEB_PID="
set "WEB_MODE=none"
set "OPEN_PORTS=!BACKEND_PORT!"

:: 6a. Start Backend API (FastAPI/Uvicorn) on 0.0.0.0:!BACKEND_PORT!
set "ANITRACK_TITLE=AniTrack Backend [0.0.0.0:!BACKEND_PORT!]"
set "ANITRACK_BIN=%ROOT_DIR%\backend\.venv\Scripts\uvicorn.exe"
set "ANITRACK_ARGS=app.main:app|--app-dir|%ROOT_DIR%\backend|--host|0.0.0.0|--port|!BACKEND_PORT!"
set "ANITRACK_WORKDIR=%ROOT_DIR%"
call :start_server_env BACKEND_PID

:: Wait briefly for Backend /health before starting frontend proxies
set "BACKEND_READY=0"
for /l %%t in (1,1,15) do (
    if "!BACKEND_READY!"=="0" (
        curl.exe -s -m 1 http://127.0.0.1:!BACKEND_PORT!/health >nul 2>&1
        if not errorlevel 1 (
            set "BACKEND_READY=1"
        ) else (
            ping -n 2 127.0.0.1 >nul
        )
    )
)
if "!BACKEND_READY!"=="1" (
    echo     [OK] Backend API healthy on 0.0.0.0:!BACKEND_PORT! ^(PID !BACKEND_PID!^)
) else (
    echo     [..] Backend API starting on 0.0.0.0:!BACKEND_PORT! ^(PID !BACKEND_PID!^)
)

:: 6b. Start Admin Web Vite Dev Server on 0.0.0.0:!ADMIN_PORT! (relative /api/v1 proxy so LAN browsers stay same-origin)
if "!ADMIN_AVAILABLE!"=="1" (
    set "VITE_API_BASE_URL="
    set "VITE_BACKEND_TARGET=http://127.0.0.1:!BACKEND_PORT!"
    set "ANITRACK_TITLE=AniTrack Admin Web [0.0.0.0:!ADMIN_PORT!]"
    set "ANITRACK_BIN=%ROOT_DIR%\admin-web\node_modules\.bin\vite.cmd"
    set "ANITRACK_ARGS=--host|0.0.0.0|--port|!ADMIN_PORT!|--strictPort"
    set "ANITRACK_WORKDIR=%ROOT_DIR%\admin-web"
    call :start_server_env ADMIN_PID
    set "OPEN_PORTS=!OPEN_PORTS!, !ADMIN_PORT!"
    echo     [OK] Admin Web Vite dev server starting on 0.0.0.0:!ADMIN_PORT! ^(PID !ADMIN_PID!^)
)

:: 6c. Start Flutter Web Server on 0.0.0.0:!WEB_PORT!
set "HAS_FLUTTER=0"
where flutter >nul 2>&1
if not errorlevel 1 set "HAS_FLUTTER=1"

if "!PREBUILT_WEB!"=="0" (
    if "!HAS_FLUTTER!"=="1" (
        set "WEB_MODE=flutter"
        set "ANITRACK_TITLE=AniTrack Flutter Web [0.0.0.0:!WEB_PORT!]"
        set "ANITRACK_BIN=flutter"
        set "ANITRACK_ARGS=run|-d|web-server|--web-hostname|0.0.0.0|--web-port|!WEB_PORT!|--dart-define=ANITRACK_API_BASE_URL=http://127.0.0.1:!BACKEND_PORT!/api/v1|--dart-define=ANITRACK_WS_BASE_URL=ws://127.0.0.1:!BACKEND_PORT!"
        set "ANITRACK_WORKDIR=%ROOT_DIR%\frontend"
        call :start_server_env WEB_PID
        set "OPEN_PORTS=!OPEN_PORTS!, !WEB_PORT!"
        echo     [..] Flutter Web compiler starting on 0.0.0.0:!WEB_PORT! ^(PID !WEB_PID!; allow ~30s on cold compile^)
    )
)
if "!WEB_MODE!"=="none" (
    if exist "%ROOT_DIR%\frontend\build\web\index.html" (
        set "WEB_MODE=static"
        set "ANITRACK_TITLE=AniTrack Web Static [0.0.0.0:!WEB_PORT!]"
        set "ANITRACK_BIN=%ROOT_DIR%\backend\.venv\Scripts\python.exe"
        set "ANITRACK_ARGS=-m|http.server|!WEB_PORT!|--bind|0.0.0.0|--directory|%ROOT_DIR%\frontend\build\web"
        set "ANITRACK_WORKDIR=%ROOT_DIR%"
        call :start_server_env WEB_PID
        set "OPEN_PORTS=!OPEN_PORTS!, !WEB_PORT!"
        echo     [OK] Prebuilt Flutter Web serving on 0.0.0.0:!WEB_PORT! ^(PID !WEB_PID!^)
    ) else (
        echo     [WARN] Neither Flutter CLI nor frontend\build\web\index.html was found; skipping Web server.
    )
)

:: 7. Optionally launch Windows Desktop client unless --servers-only was specified
if "!LAUNCH_DESKTOP!"=="1" if exist "%ROOT_DIR%\frontend\build\windows\x64\runner\Release\anitrack.exe" (
    echo Launching AniTrack Windows Desktop Application...
    start "" "%ROOT_DIR%\frontend\build\windows\x64\runner\Release\anitrack.exe"
    if not "!BACKEND_PORT!"=="8000" (
        echo     [NOTE] Backend bound to port !BACKEND_PORT!; update Local Backend Origin in desktop Settings if needed.
    )
)

echo.
echo ========================================================
echo   AniTrack Servers Active ^(Bound to 0.0.0.0 / LAN^)
echo ========================================================
echo   Primary LAN IP : !LAN_IP!
echo.
echo   Backend API    : http://localhost:!BACKEND_PORT!
echo                    http://!LAN_IP!:!BACKEND_PORT!
echo   API Docs       : http://!LAN_IP!:!BACKEND_PORT!/docs
if exist "%ROOT_DIR%\admin-web\dist\index.html" (
    echo   Built Admin UI : http://!LAN_IP!:!BACKEND_PORT!/admin
)
if "!ADMIN_AVAILABLE!"=="1" (
    echo.
    echo   Admin Web Dev  : http://localhost:!ADMIN_PORT!
    echo                    http://!LAN_IP!:!ADMIN_PORT!
)
if not "!WEB_MODE!"=="none" (
    echo.
    echo   Flutter Web    : http://localhost:!WEB_PORT!
    echo                    http://!LAN_IP!:!WEB_PORT!
)
echo.
echo   Note: If LAN devices time out, allow inbound TCP on ports
echo         !OPEN_PORTS! ^(Private network^) in Windows Firewall.
echo   Keep this window open while servers run.
echo   Press any key to stop all launched servers and exit.
echo ========================================================
pause >nul

:: Terminate only the server process trees started by this launcher
echo.
echo Shutting down launched AniTrack servers...
if defined WEB_PID taskkill /f /t /pid !WEB_PID! >nul 2>&1
if defined ADMIN_PID taskkill /f /t /pid !ADMIN_PID! >nul 2>&1
if defined BACKEND_PID taskkill /f /t /pid !BACKEND_PID! >nul 2>&1
echo All launched AniTrack servers stopped.
exit /b 0

:find_free_port
set "ANITRACK_START_PORT=%~1"
set "ANITRACK_AVOID_PORTS=%~3"
for /f "usebackq delims=" %%p in (`powershell -NoProfile -ExecutionPolicy Bypass -Command "$p = [int]$env:ANITRACK_START_PORT; $avoid = @($env:ANITRACK_AVOID_PORTS -split ',' | Where-Object { $_ } | ForEach-Object { [int]$_ }); function Test-PortBusy([int]$port) { try { return [bool](Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction Stop) } catch { return [bool]([System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq $port }) } }; while (($avoid -contains $p) -or (Test-PortBusy $p)) { $p++ }; $p"`) do set "%~2=%%p"
goto :eof

:start_server_env
for /f "usebackq delims=" %%p in (`powershell -NoProfile -ExecutionPolicy Bypass -Command "$proc = Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-Command','$Host.UI.RawUI.WindowTitle = $env:ANITRACK_TITLE; $argList = $env:ANITRACK_ARGS.Split([char]124); & $env:ANITRACK_BIN @argList') -WorkingDirectory $env:ANITRACK_WORKDIR -WindowStyle Minimized -PassThru; $proc.Id"`) do set "%~1=%%p"
goto :eof
