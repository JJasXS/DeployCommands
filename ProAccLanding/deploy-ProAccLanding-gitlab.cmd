@echo off
setlocal EnableExtensions
title ProAcc Landing CMS Deploy (GitLab)

REM =============================================================================
REM ProAcc Landing CMS (Django + Unfold admin) -- Windows service deploy from GitLab
REM Double-click OK -- auto-elevates.
REM
REM Settings live in %DATA_DIR%\.env (outside the app folder, kept across deploys).
REM First run opens Notepad with a template. Needed: PROACC_HOSTS, AWS keys, tenant API URL.
REM Login is e-mail OTP from SY_USER in the tenant's Firebird DB (tenant code LANDING).
REM
REM Server binds 127.0.0.1 only: put your HTTPS reverse proxy / tunnel in front of
REM http://127.0.0.1:%SITE_PORT% and forward X-Forwarded-Proto. The CMS redirects http to https.
REM Content, users and Like counts live in %DATA_DIR% and survive every redeploy.
REM Needs: Python 3.12+, Firebird client (fbclient.dll) on this PC for the SY_USER lookup.
REM =============================================================================

REM ------------ EDIT FOR EACH CLIENT ------------
set "APP_NAME=ProAccLanding"
set "REPO_URL=https://gitlabsvr.oneclickclouds.com/softwaredevelopment/ProAccLanding.git"
set "GIT_BRANCH=main"

set "WORK_DIR=C:\Deploy\ProAccLanding"
set "APP_DIR=C:\Apps\ProAccLanding"
set "DATA_DIR=C:\Apps\ProAccLanding-data"
set "SITE_PORT=8090"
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
echo [%DATE% %TIME%] ProAcc Landing CMS deploy GitLab (Administrator)
echo.

where git >nul 2>&1
if errorlevel 1 (
  echo Installing Git via winget...
  winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements
)
call :findpy
if not defined PYTHON_TAG (
  echo Installing Python 3.13 via winget...
  winget install --id Python.Python.3.13 -e --source winget --accept-package-agreements --accept-source-agreements
  call :findpy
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
if not defined PYTHON_TAG (
  echo ERROR: Python 3.12 or newer not available via the py launcher.
  echo Install Python 3.13 ^(py launcher included^), open a new Admin CMD and retry.
  goto :fail
)
echo Using Python %PYTHON_TAG%

echo [1/8] Stop / remove old service...
sc query "%APP_NAME%" >nul 2>&1
if not errorlevel 1 (
  nssm stop "%APP_NAME%" >nul 2>&1
  timeout /t 3 /nobreak >nul
)
nssm remove "%APP_NAME%" confirm >nul 2>&1
sc delete "%APP_NAME%" >nul 2>&1
timeout /t 2 /nobreak >nul

echo [2/8] Free port %SITE_PORT%...
for /f "tokens=5" %%P in ('netstat -ano ^| findstr "127.0.0.1:%SITE_PORT% 0.0.0.0:%SITE_PORT%" ^| findstr LISTENING') do (
  echo   Ending PID %%P
  taskkill /F /PID %%P >nul 2>&1
)
timeout /t 1 /nobreak >nul

echo [3/8] Clone GitLab...
if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
git clone --depth 1 -b %GIT_BRANCH% "%REPO_URL%" "%WORK_DIR%"
if errorlevel 1 (
  echo ERROR: git clone failed.
  goto :fail
)
if not exist "%WORK_DIR%\manage.py" (
  echo ERROR: clone missing manage.py ^(not the CMS?^)
  goto :fail
)
if not exist "%WORK_DIR%\requirements-production.txt" (
  echo ERROR: clone missing requirements-production.txt
  goto :fail
)

echo [4/8] Settings file %DATA_DIR%\.env ...
if not exist "%DATA_DIR%" mkdir "%DATA_DIR%"
set "ENV_FILE=%DATA_DIR%\.env"
if not exist "%ENV_FILE%" (
  echo   First run: creating a template and opening Notepad.
  (
    echo # ProAcc Landing CMS settings -- saved outside the app folder, kept across deploys.
    echo # PROACC_HOSTS: public hostname^(s^), comma-separated, no spaces, no wildcard.
    echo PROACC_HOSTS=
    echo # Test install on plain http ^(for example http://localhost:8090^): set PROACC_HOSTS=localhost and keep the next line.
    echo # Remove it once an HTTPS proxy and a real hostname are in place.
    echo PROACC_ALLOW_HTTP=1
    echo PROACC_TENANT_CODE=LANDING
    echo AWS_REGION=ap-southeast-1
    echo AWS_ACCESS_KEY_ID=
    echo AWS_SECRET_ACCESS_KEY=
    echo TENANT_BOOTSTRAP_API_URL=
  ) > "%ENV_FILE%"
  start /wait notepad "%ENV_FILE%"
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0prepare-env.ps1" -EnvPath "%ENV_FILE%" -Action validate
if errorlevel 1 (
  echo.
  echo Fix the settings file above, then run this deploy again:
  echo   %ENV_FILE%
  goto :fail
)

echo [5/8] Copy site to %APP_DIR%...
if exist "%APP_DIR%" rmdir /s /q "%APP_DIR%"
mkdir "%APP_DIR%"
robocopy "%WORK_DIR%" "%APP_DIR%" /E /XD .git .venv private /R:2 /W:2 /NFL /NDL /NJH /NJS /NP
if errorlevel 8 (
  echo ERROR: copy failed.
  goto :fail
)

echo [6/8] Python venv + packages + database...
REM The service runs as LocalSystem, which cannot resolve the per-user "py" launcher.
REM A venv python.exe is a fixed path that works for any account.
py -%PYTHON_TAG% -m venv "%APP_DIR%\.venv"
if not exist "%APP_DIR%\.venv\Scripts\python.exe" (
  echo ERROR: venv create failed.
  goto :fail
)
"%APP_DIR%\.venv\Scripts\python.exe" -m pip install --disable-pip-version-check -q -r "%APP_DIR%\requirements-production.txt"
if errorlevel 1 (
  echo ERROR: pip install failed.
  goto :fail
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0prepare-env.ps1" -EnvPath "%ENV_FILE%" -Action manage -DataDir "%DATA_DIR%" -AppDir "%APP_DIR%"
if errorlevel 1 goto :fail

echo [7/8] Install + start service...
nssm install "%APP_NAME%" "%APP_DIR%\.venv\Scripts\python.exe"
if errorlevel 1 (
  echo ERROR: nssm install failed.
  goto :fail
)
nssm set "%APP_NAME%" AppParameters "-m waitress --listen=127.0.0.1:%SITE_PORT% --trusted-proxy=127.0.0.1 --trusted-proxy-headers=x-forwarded-proto website.wsgi:application"
nssm set "%APP_NAME%" AppDirectory "%APP_DIR%"
nssm set "%APP_NAME%" AppStdout "%DATA_DIR%\service-output.log"
nssm set "%APP_NAME%" AppStderr "%DATA_DIR%\service-error.log"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0prepare-env.ps1" -EnvPath "%ENV_FILE%" -Action service -DataDir "%DATA_DIR%" -Service "%APP_NAME%"
if errorlevel 1 goto :fail
nssm set "%APP_NAME%" AppExit Default Restart
nssm set "%APP_NAME%" AppRestartDelay 5000
nssm set "%APP_NAME%" Start SERVICE_AUTO_START
nssm set "%APP_NAME%" DisplayName "ProAcc Landing CMS"
nssm set "%APP_NAME%" Description "ProAcc Landing CMS on 127.0.0.1:%SITE_PORT% (behind HTTPS proxy)."
nssm start "%APP_NAME%"
timeout /t 6 /nobreak >nul

echo [8/8] Verify...
echo.
nssm status "%APP_NAME%"
REM The app redirects http to https unless the proxy says https, so send that header.
powershell -NoProfile -Command "foreach ($p in '/','/admin/login/') { try { $r=Invoke-WebRequest ('http://127.0.0.1:%SITE_PORT%'+$p) -Headers @{'X-Forwarded-Proto'='https'} -UseBasicParsing -TimeoutSec 15; $p + '  HTTP ' + $r.StatusCode } catch { $p + '  FAILED: ' + $_.Exception.Message } }"
echo.
echo Site:   http://127.0.0.1:%SITE_PORT%/  ^(local only; point your HTTPS proxy here^)
echo Admin:  /admin/  -- sign in with the e-mail of an active SY_USER; a 6-digit code is e-mailed.
echo Data:   %DATA_DIR%  ^(content, users, likes -- kept across deploys^)
echo Config: %ENV_FILE%
echo Logs:   %DATA_DIR%\service-error.log
echo.
echo Done. Press any key to close.
pause
endlocal
exit /b 0

:findpy
set "PYTHON_TAG="
for %%V in (3.13 3.12 3.14) do if not defined PYTHON_TAG (py -%%V -c "import sys" >nul 2>&1 && set "PYTHON_TAG=%%V")
exit /b 0

:fail
echo.
echo Deploy FAILED. Press any key to close.
pause
endlocal
exit /b 1
