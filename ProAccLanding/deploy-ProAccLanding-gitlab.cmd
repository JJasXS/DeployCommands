@echo off
setlocal EnableExtensions
title ProAcc Landing Deploy (GitLab)

REM =============================================================================
REM ProAcc Landing website -- Windows service deploy from GitLab
REM Double-click OK -- auto-elevates. No .env needed (stdlib-only Python server).
REM
REM Server binds 127.0.0.1 only: put your HTTPS reverse proxy / tunnel in front
REM of http://127.0.0.1:%SITE_PORT%. No firewall rule is added.
REM Likes database lives OUTSIDE the app folder and survives every redeploy.
REM =============================================================================

REM ------------ EDIT FOR EACH CLIENT ------------
set "APP_NAME=ProAccLanding"
set "REPO_URL=https://gitlabsvr.oneclickclouds.com/softwaredevelopment/ProAccLanding.git"
set "GIT_BRANCH=main"

set "WORK_DIR=C:\Deploy\ProAccLanding"
set "APP_DIR=C:\Apps\ProAccLanding"
set "DATA_DIR=C:\Apps\ProAccLanding-data"
set "SITE_PORT=8090"
set "PYTHON_TAG=3.11"
REM 1 = secure cookies (site served over HTTPS), 0 = plain http
set "SITE_HTTPS=1"
REM ----------------------------------------------

REM --- Auto-elevate (first window closes; a new Admin window opens) ---
net session >nul 2>&1
if errorlevel 1 (
  echo.
  echo This window is not Administrator.
  echo Requesting UAC elevation -- click YES...
  (
    echo Set sh = CreateObject^("Shell.Application"^)
    echo sh.ShellExecute "cmd.exe", "/k cd /d ""%~dp0"" ^& call ""%~f0""", "%~dp0", "runas", 1
  ) > "%TEMP%\elevate_proacclanding.vbs"
  wscript //nologo "%TEMP%\elevate_proacclanding.vbs"
  if errorlevel 1 (
    echo.
    echo ERROR: Could not request elevation.
    echo Right-click this file -^> Run as administrator
    pause
    exit /b 1
  )
  pause
  exit /b 0
)

cd /d "%~dp0"
echo.
echo [%DATE% %TIME%] ProAcc Landing deploy GitLab (Administrator)
echo.

where git >nul 2>&1
if errorlevel 1 (
  echo Installing Git via winget...
  winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements
)
where py >nul 2>&1
if errorlevel 1 (
  echo Installing Python %PYTHON_TAG% via winget...
  winget install --id Python.Python.3.11 -e --source winget --accept-package-agreements --accept-source-agreements
) else (
  py -%PYTHON_TAG% -c "import sys" >nul 2>&1
  if errorlevel 1 (
    echo Installing Python %PYTHON_TAG% via winget...
    winget install --id Python.Python.3.11 -e --source winget --accept-package-agreements --accept-source-agreements
  )
)
where nssm >nul 2>&1
if errorlevel 1 (
  echo Installing NSSM via winget...
  winget install --id NSSM.NSSM -e --source winget --accept-package-agreements --accept-source-agreements
)
set "PATH=%PATH%;%ProgramFiles%\Git\cmd;%ProgramFiles%\nssm;%ProgramFiles(x86)%\nssm;%LOCALAPPDATA%\Microsoft\WinGet\Links"
where git >nul 2>&1
if errorlevel 1 (
  echo ERROR: Git still not in PATH. Open a new Admin CMD and retry.
  goto :fail
)
where nssm >nul 2>&1
if errorlevel 1 (
  echo ERROR: nssm still not in PATH. Install NSSM, add it to PATH, then retry.
  goto :fail
)
py -%PYTHON_TAG% -c "import sys" >nul 2>&1
if errorlevel 1 (
  echo ERROR: Python %PYTHON_TAG% not available via py launcher. Install it then retry.
  goto :fail
)

echo [1/7] Stop / remove old service...
sc query "%APP_NAME%" >nul 2>&1
if not errorlevel 1 (
  nssm stop "%APP_NAME%" >nul 2>&1
  timeout /t 3 /nobreak >nul
)
nssm remove "%APP_NAME%" confirm >nul 2>&1
sc delete "%APP_NAME%" >nul 2>&1
timeout /t 2 /nobreak >nul

echo [2/7] Free port %SITE_PORT%...
for /f "tokens=5" %%P in ('netstat -ano ^| findstr "127.0.0.1:%SITE_PORT% 0.0.0.0:%SITE_PORT%" ^| findstr LISTENING') do (
  echo   Ending PID %%P
  taskkill /F /PID %%P >nul 2>&1
)
timeout /t 1 /nobreak >nul

echo [3/7] Clone GitLab...
if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
git clone --depth 1 -b %GIT_BRANCH% "%REPO_URL%" "%WORK_DIR%"
if errorlevel 1 (
  echo ERROR: git clone failed.
  goto :fail
)
if not exist "%WORK_DIR%\server.py" (
  echo ERROR: clone missing server.py
  goto :fail
)

echo [4/7] Copy site to %APP_DIR%...
if exist "%APP_DIR%" rmdir /s /q "%APP_DIR%"
mkdir "%APP_DIR%"
robocopy "%WORK_DIR%" "%APP_DIR%" /E /XD .git /R:2 /W:2 /NFL /NDL /NJH /NJS /NP
if errorlevel 8 (
  echo ERROR: copy failed.
  goto :fail
)
if not exist "%DATA_DIR%" mkdir "%DATA_DIR%"

echo [5/7] Python venv + NSSM install...
REM The service runs as LocalSystem, which cannot resolve the per-user "py" launcher.
REM A venv python.exe is a fixed path that works for any account.
py -%PYTHON_TAG% -m venv "%APP_DIR%\.venv"
if not exist "%APP_DIR%\.venv\Scripts\python.exe" (
  echo ERROR: venv create failed.
  goto :fail
)
nssm install "%APP_NAME%" "%APP_DIR%\.venv\Scripts\python.exe" "server.py --port %SITE_PORT%"
if errorlevel 1 (
  echo ERROR: nssm install failed.
  goto :fail
)
nssm set "%APP_NAME%" AppDirectory "%APP_DIR%"
nssm set "%APP_NAME%" AppStdout "%DATA_DIR%\service-output.log"
nssm set "%APP_NAME%" AppStderr "%DATA_DIR%\service-error.log"
nssm set "%APP_NAME%" AppEnvironmentExtra "PYTHONUNBUFFERED=1" "PROACC_LIKES_DB=%DATA_DIR%\likes.sqlite3" "PROACC_HTTPS=%SITE_HTTPS%"
nssm set "%APP_NAME%" AppExit Default Restart
nssm set "%APP_NAME%" AppRestartDelay 5000
nssm set "%APP_NAME%" Start SERVICE_AUTO_START
nssm set "%APP_NAME%" DisplayName "ProAcc Landing Website"
nssm set "%APP_NAME%" Description "ProAcc landing website on 127.0.0.1:%SITE_PORT% (behind HTTPS proxy)."

echo [6/7] Start service...
nssm start "%APP_NAME%"
timeout /t 5 /nobreak >nul

echo [7/7] Verify...
echo.
nssm status "%APP_NAME%"
powershell -NoProfile -Command "try { 'HTTP ' + (Invoke-WebRequest 'http://127.0.0.1:%SITE_PORT%/' -UseBasicParsing -TimeoutSec 10).StatusCode } catch { 'HTTP check FAILED: ' + $_.Exception.Message }"
echo.
echo Site:   http://127.0.0.1:%SITE_PORT%/  ^(local only; point your HTTPS proxy here^)
echo Likes:  %DATA_DIR%\likes.sqlite3  ^(kept across deploys; back up with SQLite backup^)
echo Logs:   %DATA_DIR%\service-error.log
echo.
echo Done. Press any key to close.
pause
endlocal
exit /b 0

:fail
echo.
echo Deploy FAILED. Press any key to close.
pause
endlocal
exit /b 1
