@echo off
setlocal enableextensions enabledelayedexpansion

REM One-click launcher for Fabric (Windows)
REM - Verifies LM Studio API (configurable URL)
REM - Starts Fabric REST API (configurable port)
REM - Starts Svelte Web UI dev server (configurable port)
REM - Starts Flask UI (configurable port)
REM - Opens browser to Web UI and Flask UI
REM - Logs output to fabric_launcher.log

REM Load configuration from .env file if present
set "CONFIG_FILE=%~dp0..\.env"
if exist "%CONFIG_FILE%" (
    for /f "tokens=1,2 delims==" %%a in (%CONFIG_FILE%) do (
        set "%%a=%%b"
    )
)

REM Default configuration
set "LM_STUDIO_URL=%LM_STUDIO_URL:http://localhost:1234/v1%"
set "FABRIC_API_PORT=%FABRIC_API_PORT:8080%"
set "WEB_UI_PORT=%WEB_UI_PORT:5173%"
set "FLASK_UI_PORT=%FLASK_UI_PORT:5000%"
set "ROOT_DIR=%~dp0.."
set "LOG_FILE=%ROOT_DIR%\fabric_launcher.log"

REM Initialize log file
echo [%date% %time%] Starting Fabric launcher > "%LOG_FILE%"

REM Check for required dependencies
where go >nul 2>&1 || (
    echo [ERROR] Go is not installed or not in PATH. Please install Go.
    echo [%date% %time%] ERROR: Go not found >> "%LOG_FILE%"
    pause
    exit /b 1
)
where python >nul 2>&1 || (
    echo [ERROR] Python is not installed or not in PATH. Please install Python.
    echo [%date% %time%] ERROR: Python not found >> "%LOG_FILE%"
    pause
    exit /b 1
)
where npm >nul 2>&1 || where pnpm >nul 2>&1 || (
    echo [ERROR] Neither npm nor pnpm is installed. Please install Node.js or pnpm.
    echo [%date% %time%] ERROR: Node.js/pnpm not found >> "%LOG_FILE%"
    pause
    exit /b 1
)

pushd "%ROOT_DIR%"

REM Check LM Studio API
echo Checking LM Studio API at %LM_STUDIO_URL%...
powershell -NoProfile -Command "try { $r=Invoke-WebRequest -UseBasicParsing -Uri '%LM_STUDIO_URL%/models' -TimeoutSec 2; exit 0 } catch { exit 1 }" >> "%LOG_FILE%" 2>&1
if errorlevel 1 (
    echo [WARN] LM Studio API not reachable at %LM_STUDIO_URL%.
    echo        Start LM Studio and enable the local server with a loaded model.
    echo [%date% %time%] WARN: LM Studio API not reachable >> "%LOG_FILE%"
) else (
    echo [OK] LM Studio API detected on %LM_STUDIO_URL%
    echo [%date% %time%] OK: LM Studio API detected >> "%LOG_FILE%"
)

REM Check if ports are available
powershell -NoProfile -Command "try { (New-Object Net.Sockets.TcpClient).Connect('127.0.0.1',%FABRIC_API_PORT%); exit 1 } catch { exit 0 }" >> "%LOG_FILE%" 2>&1
if errorlevel 1 (
    echo [ERROR] Port %FABRIC_API_PORT% is already in use. Please free the port or change FABRIC_API_PORT.
    echo [%date% %time%] ERROR: Port %FABRIC_API_PORT% in use >> "%LOG_FILE%"
    pause
    exit /b 1
)
powershell -NoProfile -Command "try { (New-Object Net.Sockets.TcpClient).Connect('127.0.0.1',%WEB_UI_PORT%); exit 1 } catch { exit 0 }" >> "%LOG_FILE%" 2>&1
if errorlevel 1 (
    echo [ERROR] Port %WEB_UI_PORT% is already in use. Please free the port or change WEB_UI_PORT.
    echo [%date% %time%] ERROR: Port %WEB_UI_PORT% in use >> "%LOG_FILE%"
    pause
    exit /b 1
)
powershell -NoProfile -Command "try { (New-Object Net.Sockets.TcpClient).Connect('127.0.0.1',%FLASK_UI_PORT%); exit 1 } catch { exit 0 }" >> "%LOG_FILE%" 2>&1
if errorlevel 1 (
    echo [ERROR] Port %FLASK_UI_PORT% is already in use. Please free the port or change FLASK_UI_PORT.
    echo [%date% %time%] ERROR: Port %FLASK_UI_PORT% in use >> "%LOG_FILE%"
    pause
    exit /b 1
)

REM Start Fabric REST API
echo Starting Fabric REST API on http://localhost:%FABRIC_API_PORT%...
start "Fabric API" cmd /c "go run ./cmd/fabric --serve --address=:%FABRIC_API_PORT% >> ""%LOG_FILE%"" 2>&1"
echo [%date% %time%] Starting Fabric REST API on port %FABRIC_API_PORT% >> "%LOG_FILE%"

REM Wait for Fabric API port (up to 30s)
echo Waiting for Fabric API to be ready...
for /l %%i in (1,1,60) do (
    powershell -NoProfile -Command "try { (New-Object Net.Sockets.TcpClient).Connect('127.0.0.1',%FABRIC_API_PORT%); exit 0 } catch { exit 1 }" >> "%LOG_FILE%" 2>&1
    if not errorlevel 1 (
        echo [OK] Fabric API ready on port %FABRIC_API_PORT%
        echo [%date% %time%] OK: Fabric API ready on port %FABRIC_API_PORT% >> "%LOG_FILE%"
        goto :api_ready
    )
    >nul timeout /t 1 /nobreak
)
echo [WARN] Could not verify Fabric API on port %FABRIC_API_PORT%. Continuing...
echo [%date% %time%] WARN: Fabric API not verified on port %FABRIC_API_PORT% >> "%LOG_FILE%"
:api_ready

REM Install web dependencies
set "WEB_DIR=%ROOT_DIR%\web"
if not exist "%WEB_DIR%" (
    echo [ERROR] Web directory %WEB_DIR% does not exist.
    echo [%date% %time%] ERROR: Web directory not found >> "%LOG_FILE%"
    pause
    exit /b 1
)
pushd "%WEB_DIR%"
if exist pnpm-lock.yaml (
    call where pnpm >nul 2>&1 && (
        echo Installing web dependencies with pnpm...
        call pnpm install >> "%LOG_FILE%" 2>&1
    ) || (
        echo [INFO] pnpm not found. Falling back to npm.
        echo [%date% %time%] INFO: Falling back to npm >> "%LOG_FILE%"
        call npm install >> "%LOG_FILE%" 2>&1
    )
) else (
    echo Installing web dependencies with npm...
    call npm install >> "%LOG_FILE%" 2>&1
)

REM Start Web UI dev server
echo Starting Web UI on http://localhost:%WEB_UI_PORT%...
call where pnpm >nul 2>&1 && (
    start "Fabric Web UI" cmd /c "pnpm run dev >> ""%LOG_FILE%"" 2>&1"
) || (
    start "Fabric Web UI" cmd /c "npm run dev >> ""%LOG_FILE%"" 2>&1"
)
echo [%date% %time%] Starting Web UI on port %WEB_UI_PORT% >> "%LOG_FILE%"

REM Start Flask UI
set "FLASK_DIR=%ROOT_DIR%\FabricWebUI"
if not exist "%FLASK_DIR%\app.py" (
    echo [ERROR] Flask app not found at %FLASK_DIR%\app.py.
    echo [%date% %time%] ERROR: Flask app not found >> "%LOG_FILE%"
    pause
    exit /b 1
)
echo Starting Flask UI on http://localhost:%FLASK_UI_PORT%...
start "Fabric Flask UI" cmd /c "cd %FLASK_DIR% && python app.py >> ""%LOG_FILE%"" 2>&1"
echo [%date% %time%] Starting Flask UI on port %FLASK_UI_PORT% >> "%LOG_FILE%"

REM Wait for Web UI port (up to 30s)
echo Waiting for Web UI to be ready...
for /l %%i in (1,1,60) do (
    powershell -NoProfile -Command "try { (New-Object Net.Sockets.TcpClient).Connect('127.0.0.1',%WEB_UI_PORT%); exit 0 } catch { exit 1 }" >> "%LOG_FILE%" 2>&1
    if not errorlevel 1 (
        echo [OK] Web UI ready on port %WEB_UI_PORT%
        echo [%date% %time%] OK: Web UI ready on port %WEB_UI_PORT% >> "%LOG_FILE%"
        goto :ui_ready
    )
    >nul timeout /t 1 /nobreak
)
echo [WARN] Could not verify Web UI on port %WEB_UI_PORT%.
echo [%date% %time%] WARN: Web UI not verified on port %WEB_UI_PORT% >> "%LOG_FILE%"
:ui_ready

REM Wait for Flask UI port (up to 30s)
echo Waiting for Flask UI to be ready...
for /l %%i in (1,1,60) do (
    powershell -NoProfile -Command "try { (New-Object Net.Sockets.TcpClient).Connect('127.0.0.1',%FLASK_UI_PORT%); exit 0 } catch { exit 1 }" >> "%LOG_FILE%" 2>&1
    if not errorlevel 1 (
        echo [OK] Flask UI ready on port %FLASK_UI_PORT%
        echo [%date% %time%] OK: Flask UI ready on port %FLASK_UI_PORT% >> "%LOG_FILE%"
        goto :flask_ready
    )
    >nul timeout /t 1 /nobreak
)
echo [WARN] Could not verify Flask UI on port %FLASK_UI_PORT%.
echo [%date% %time%] WARN: Flask UI not verified on port %FLASK_UI_PORT% >> "%LOG_FILE%"
:flask_ready

REM Open browser to Web UI
echo Opening browser to http://localhost:%WEB_UI_PORT%...
start "" "http://localhost:%WEB_UI_PORT%"
echo [%date% %time%] Opened browser to Web UI >> "%LOG_FILE%"

REM Open browser to Flask UI
echo Opening browser to Flask UI at http://localhost:%FLASK_UI_PORT%...
start "" "http://localhost:%FLASK_UI_PORT%"
echo [%date% %time%] Opened browser to Flask UI >> "%LOG_FILE%"

popd

echo All set. Close the background command windows or press Ctrl+C here to stop servers.
echo Log file: %LOG_FILE%
pause
exit /b 0