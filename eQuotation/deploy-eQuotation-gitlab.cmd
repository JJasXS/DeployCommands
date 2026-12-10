@echo off
setlocal EnableExtensions EnableDelayedExpansion
title ProAcc eQuotation Deploy (GitLab)

REM =============================================================================
REM ProAcc eQuotation -- full Windows deploy from GitLab
REM Double-click OK -- auto-elevates. Collects .env FIRST (Notepad), then deploy.
REM
REM Required .env keys:
REM   TENANT_CODE
REM   TENANT_BOOTSTRAP_API_URL
REM   AWS_REGION
REM   AWS_ACCESS_KEY_ID
REM   AWS_SECRET_ACCESS_KEY
REM
REM Keep validate-env.ps1 in the SAME folder as this .cmd
REM Scripts auto-install Git, Python 3.11, and NSSM via winget when missing
REM =============================================================================

REM ------------ EDIT FOR EACH CLIENT ------------
set "APP_NAME=ProAcc_eQuotation"
REM SSH form (often blocked on port 22): git@gitlabsvr.oneclickclouds.com:softwaredevelopment/eQuotation.git
set "REPO_URL=https://gitlabsvr.oneclickclouds.com/softwaredevelopment/eQuotation.git"
set "GIT_BRANCH=main"

set "WORK_DIR=C:\Deploy\eQuotation"
set "APP_DIR=C:\Apps\eQuotation"
set "DATA_KEEP=C:\Deploy\eQuotation-data-keep"
set "DATA_FILES=*.db *.db-* *.sqlite3 *.sqlite3-* .flask_secret"
set "FLASK_PORT=8880"
set "PYTHON_TAG=3.11"
set "FW_RULE_NAME=eQuote %FLASK_PORT%"
set "ENV_PREP=%TEMP%\ProAcc_eQuotation.env.prepared"
set "ENV_BACKUP=%TEMP%\ProAcc_eQuotation_env_backup.bak"
REM ----------------------------------------------

REM Remember interactive user before UAC (Admin session is a different account).
echo %USERDOMAIN%\%USERNAME%> "%TEMP%\ProAcc_eQuotation.restart-user.txt"

REM --- Auto-elevate (first window closes; a new Admin window opens) ---
net session >nul 2>&1
if errorlevel 1 (
  echo.
  echo This window is not Administrator.
  echo Requesting UAC elevation -- click YES...
  echo A NEW Admin window will open with cmd /k ^(stays open^).
  echo.
  (
    echo Set sh = CreateObject^("Shell.Application"^)
    echo sh.ShellExecute "cmd.exe", "/k cd /d ""%~dp0"" ^& call ""%~f0""", "%~dp0", "runas", 1
  ) > "%TEMP%\elevate_equotation.vbs"
  wscript //nologo "%TEMP%\elevate_equotation.vbs"
  if errorlevel 1 (
    echo.
    echo ERROR: Could not request elevation.
    echo Right-click this file -^> Run as administrator
    pause
    exit /b 1
  )
  echo.
  echo If no Admin window appeared, right-click this file and choose "Run as administrator".
  pause
  exit /b 0
)

cd /d "%~dp0"
echo.
echo [%DATE% %TIME%] eQuotation deploy GitLab (Administrator)
echo Script: %~f0
echo Folder: %~dp0
echo.

if not exist "C:\Temp" mkdir "C:\Temp"

REM =============================================================================
REM STEP 0 -- Enter .env FIRST (Notepad). Deploy starts only after Save + Close.
REM =============================================================================
echo ========== STEP 0 / ENV ==========
echo Fill these values, Save, then CLOSE Notepad:
echo   TENANT_CODE=...
echo   TENANT_BOOTSTRAP_API_URL=https://...execute-api.../proacc-tenant-config-api
echo   AWS_REGION=ap-southeast-1
echo   AWS_ACCESS_KEY_ID=...
echo   AWS_SECRET_ACCESS_KEY=...
echo   PUBLIC_SITE_NAME=your-site-name  ^(→ https://your-site-name.oneclickclouds.com^)
echo   SQLACC_SDK_* + WRITE_PROVIDER=Sdk  (local COM; set SQLACC_SDK_PASSWORD)
echo.
echo Tip: AWS keys are usually the same for every client; TENANT_CODE / PUBLIC_SITE_NAME / FDB change.
echo.

if exist "%APP_DIR%\.env" (
  copy /Y "%APP_DIR%\.env" "%ENV_PREP%" >nul
  echo Prefill: copied from %APP_DIR%\.env
) else if exist "%ENV_BACKUP%" (
  copy /Y "%ENV_BACKUP%" "%ENV_PREP%" >nul
  echo Prefill: copied from %ENV_BACKUP%
) else if exist "C:\Temp\eQuotation.env.backup" (
  copy /Y "C:\Temp\eQuotation.env.backup" "%ENV_PREP%" >nul
  echo Prefill: copied from C:\Temp\eQuotation.env.backup
) else (
  (
    echo # ProAcc eQuotation - tenant + AWS + local SDK ^(off paid REST^)
    echo TENANT_CODE=
    echo TENANT_BOOTSTRAP_API_URL=
    echo AWS_REGION=ap-southeast-1
    echo AWS_ACCESS_KEY_ID=
    echo AWS_SECRET_ACCESS_KEY=
    echo.
    echo # Firebird path/user/password: Dynamo database.* + dbPasswordSecretRef ^(not .env^)
    echo # SDK login: SM proacc/tenant/{TENANT}/sdkConnections
    echo.
    echo # Public hostname label for supplier RFQ emails ^(equotehub → https://equotehub.oneclickclouds.com^)
    echo PUBLIC_SITE_NAME=your-site-name
    echo # Or full URL instead: SUPPLIER_PORTAL_BASE_URL=https://your-site-name.oneclickclouds.com
    echo.
    echo # SQL Account COM SDK feature flags
    echo SQL_ACCOUNTING_WRITE_PROVIDER=Sdk
    echo SQL_ACCOUNTING_QUOTATION_WRITE_PROVIDER=Sdk
    echo SQL_ACCOUNTING_PR_WRITE_PROVIDER=Sdk
    echo SQL_ACCOUNTING_PO_WRITE_PROVIDER=Sdk
    echo SQL_ACCOUNTING_JO_WRITE_PROVIDER=Sdk
    echo SQL_ACCOUNTING_BLOCK_REST_HTTP=true
    echo SQL_ACCOUNTING_MASTER_READ_PROVIDER=Firebird
    echo SQLACC_SDK_QUOTATION_CUD_ENABLED=true
    echo SQLACC_SDK_PR_CUD_ENABLED=true
    echo SQLACC_SDK_PO_CUD_ENABLED=true
    echo SQLACC_SDK_JO_CUD_ENABLED=true
    echo SQLACC_SDK_GR_CUD_ENABLED=true
    echo SQLACC_SDK_DO_CUD_ENABLED=true
    echo SQLACC_SDK_ALLOW_LIVE_COM=true
  ) > "%ENV_PREP%"
  echo Prefill: new template created
)

echo.
echo Opening Notepad: %ENV_PREP%
echo After you Save and Close Notepad, deploy continues...
echo.
notepad "%ENV_PREP%"

set "ENV_VALIDATOR=%~dp0validate-env.ps1"
if not exist "%ENV_VALIDATOR%" set "ENV_VALIDATOR=C:\Temp\validate-eQuotation-env.ps1"
if not exist "%ENV_VALIDATOR%" (
  echo ERROR: validate-env.ps1 not found next to this script or in C:\Temp.
  echo Put validate-env.ps1 in the SAME folder as this .cmd
  goto :fail
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%ENV_VALIDATOR%" -EnvPath "%ENV_PREP%"
if errorlevel 1 (
  echo.
  echo .env is incomplete. Fix the 4 values and run this script again.
  goto :fail
)

REM A server deploy is always production: APP=dev shows login codes to anyone who asks.
powershell -NoProfile -Command "$p='%ENV_PREP%'; $l=@(Get-Content -LiteralPath $p | Where-Object { $_ -notmatch '^\s*(APP|FLASK_ENV|EQ_ENV|FLASK_DEBUG)\s*=' }) + 'APP=prod'; [IO.File]::WriteAllLines($p, [string[]]$l)"
if errorlevel 1 (
  echo ERROR: could not set APP=prod in the prepared .env.
  goto :fail
)
echo APP=prod set. Development settings removed.

copy /Y "%ENV_PREP%" "%ENV_BACKUP%" >nul
copy /Y "%ENV_PREP%" "C:\Temp\eQuotation.env.backup" >nul
echo Env saved. Starting deploy...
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
where py >nul 2>&1
if errorlevel 1 (
  echo ERROR: py launcher not found. Install Python %PYTHON_TAG% then retry.
  goto :fail
)
py -%PYTHON_TAG% -c "import sys" >nul 2>&1
if errorlevel 1 (
  echo ERROR: Python %PYTHON_TAG% not available via py launcher. Install Python %PYTHON_TAG% then retry.
  goto :fail
)

echo [0/13] Firewall allow inbound TCP %FLASK_PORT%...
netsh advfirewall firewall show rule name="%FW_RULE_NAME%" >nul 2>&1
if errorlevel 1 (
  netsh advfirewall firewall add rule name="%FW_RULE_NAME%" dir=in action=allow protocol=TCP localport=%FLASK_PORT%
) else (
  echo   Rule already exists: %FW_RULE_NAME%
)

echo [1/13] Stop / remove old service...
sc query "%APP_NAME%" >nul 2>&1
if not errorlevel 1 (
  sc stop "%APP_NAME%" >nul 2>&1
  timeout /t 5 /nobreak >nul
)
nssm stop "%APP_NAME%" >nul 2>&1
nssm remove "%APP_NAME%" confirm >nul 2>&1
sc delete "%APP_NAME%" >nul 2>&1
timeout /t 2 /nobreak >nul

echo [2/13] Free port %FLASK_PORT%...
for /f "tokens=5" %%P in ('netstat -ano ^| findstr ":%FLASK_PORT%" ^| findstr LISTENING') do (
  echo   Ending PID %%P
  taskkill /F /PID %%P >nul 2>&1
)
timeout /t 2 /nobreak >nul

echo [3/13] Keep prepared .env backup...
echo   Using %ENV_PREP%

echo [4/13] Wipe old folders...
for %%I in ("%WORK_DIR%\..") do set "WORK_PARENT=%%~fI"
if not exist "%WORK_PARENT%" mkdir "%WORK_PARENT%"
if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
REM Keep the app's own databases and session key; stop before wiping if they cannot be saved.
if exist "%APP_DIR%\data" (
  echo   Saving %APP_DIR%\data to %DATA_KEEP%
  robocopy "%APP_DIR%\data" "%DATA_KEEP%" %DATA_FILES% /R:2 /W:2 /NFL /NDL /NJH /NJS /NP
  if errorlevel 8 (
    echo ERROR: could not save the data folder. Nothing was wiped.
    goto :fail
  )
)
if exist "%APP_DIR%" rmdir /s /q "%APP_DIR%"
timeout /t 1 /nobreak >nul
if not exist "%APP_DIR%" mkdir "%APP_DIR%"

echo [5/13] Clone GitLab...
echo   URL: %REPO_URL%
set "GIT_BRANCH_ARG="
if defined GIT_BRANCH set "GIT_BRANCH_ARG=-b %GIT_BRANCH%"
git clone --depth 1 %GIT_BRANCH_ARG% "%REPO_URL%" "%WORK_DIR%"
if errorlevel 1 (
  echo ERROR: git clone failed.
  goto :fail
)
if not exist "%WORK_DIR%\main.py" (
  echo ERROR: clone missing main.py
  goto :fail
)
if not exist "%WORK_DIR%\deploy\windows\copy-runtime-tree.cmd" (
  echo ERROR: clone missing deploy\windows\copy-runtime-tree.cmd
  goto :fail
)

echo [6/13] Copy runtime tree...
call "%WORK_DIR%\deploy\windows\copy-runtime-tree.cmd" "%WORK_DIR%" "%APP_DIR%"
if errorlevel 1 (
  echo ERROR: copy-runtime-tree failed.
  goto :fail
)
if not exist "%APP_DIR%\main.py" (
  echo ERROR: main.py missing after copy - abort.
  goto :fail
)
if not exist "%APP_DIR%\requirements.txt" (
  echo ERROR: requirements.txt missing after copy - abort.
  goto :fail
)

if exist "%DATA_KEEP%" (
  echo   Restoring data folder...
  robocopy "%DATA_KEEP%" "%APP_DIR%\data" %DATA_FILES% /R:2 /W:2 /NFL /NDL /NJH /NJS /NP
  if errorlevel 8 (
    echo ERROR: could not restore data. Your copy is in %DATA_KEEP%
    goto :fail
  )
)

echo [7/13] Install prepared .env...
copy /Y "%ENV_PREP%" "%APP_DIR%\.env" >nul
if not exist "%APP_DIR%\.env" (
  echo ERROR: failed to write %APP_DIR%\.env
  goto :fail
)

echo [8/13] Python venv + pip...
pushd "%APP_DIR%"
py -%PYTHON_TAG% -m venv .venv
if not exist ".venv\Scripts\python.exe" (
  echo ERROR: venv create failed.
  popd
  goto :fail
)
call .venv\Scripts\activate.bat
python -m pip install --upgrade pip
pip install -r requirements.txt
if errorlevel 1 (
  echo ERROR: pip install failed.
  popd
  goto :fail
)
python -c "import flask; print('Flask OK')"
if errorlevel 1 (
  echo ERROR: Flask import failed.
  popd
  goto :fail
)
popd

echo [9/13] service-env for port/host...
(
  echo set FLASK_HOST=0.0.0.0
  echo set FLASK_PORT=%FLASK_PORT%
  echo set PYTHONUNBUFFERED=1
) > "%APP_DIR%\service-env.cmd"
if exist "%APP_DIR%\deploy\windows\service-runner.cmd" (
  copy /Y "%APP_DIR%\deploy\windows\service-runner.cmd" "%APP_DIR%\service-runner.cmd" >nul
)

echo [10/13] NSSM install...
nssm install "%APP_NAME%" "%APP_DIR%\.venv\Scripts\python.exe" "%APP_DIR%\main.py"
if errorlevel 1 (
  echo ERROR: nssm install failed.
  goto :fail
)
nssm set "%APP_NAME%" AppDirectory "%APP_DIR%"
nssm set "%APP_NAME%" AppStdout "%APP_DIR%\service-output.log"
nssm set "%APP_NAME%" AppStderr "%APP_DIR%\service-error.log"
nssm set "%APP_NAME%" AppEnvironmentExtra "PYTHONUNBUFFERED=1" "FLASK_HOST=0.0.0.0" "FLASK_PORT=%FLASK_PORT%"
nssm set "%APP_NAME%" AppExit Default Restart
nssm set "%APP_NAME%" AppRestartDelay 5000
nssm set "%APP_NAME%" Start SERVICE_AUTO_START
nssm set "%APP_NAME%" DisplayName "ProAcc eQuotation"
nssm set "%APP_NAME%" Description "ProAcc eQuotation unified server (Flask + FastAPI on port %FLASK_PORT%)."

echo [11/13] Start service...
nssm start "%APP_NAME%"
timeout /t 8 /nobreak >nul

echo [12/13] Grant non-admin restart rights to deploy user...
if exist "%APP_DIR%\deploy\windows\grant-equotation-restart-rights.ps1" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%APP_DIR%\deploy\windows\grant-equotation-restart-rights.ps1" -ServiceName "%APP_NAME%"
  if errorlevel 1 echo WARNING: restart-rights grant failed — hotfixes may still need Admin.
) else if exist "%WORK_DIR%\deploy\windows\grant-equotation-restart-rights.ps1" (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%WORK_DIR%\deploy\windows\grant-equotation-restart-rights.ps1" -ServiceName "%APP_NAME%"
  if errorlevel 1 echo WARNING: restart-rights grant failed — hotfixes may still need Admin.
) else (
  echo WARNING: grant-equotation-restart-rights.ps1 not in deploy tree — skip ACL grant.
)

echo [13/13] Verify...
echo.
echo ========== VERIFY ==========
nssm status "%APP_NAME%"
sc query "%APP_NAME%"
echo.
echo Listening on %FLASK_PORT%:
netstat -ano | findstr ":%FLASK_PORT%"
echo.
if exist "%APP_DIR%\main.py" (echo main.py: OK) else (echo main.py: MISSING)
if exist "%APP_DIR%\.env" (echo .env: OK) else (echo .env: MISSING)
if exist "%APP_DIR%\.venv\Scripts\python.exe" (echo .venv: OK) else (echo .venv: MISSING)
echo.
echo Sign in through your HTTPS address. Production does not allow sign-in over plain http.
echo Approval: http://localhost:%FLASK_PORT%/approval  ^(Purchase / Sales / Receiving / Delivery^)
echo Databases / Settings: http://localhost:%FLASK_PORT%/admin/pricing-priority-rules
echo If old ApprovalPO service is still installed, run DeployCommands\retire-ApprovalPO.cmd
echo Logs:     %APP_DIR%\service-error.log
echo Hotfix:  %APP_DIR%\deploy\windows\restart-equotation.cmd ^(no Admin after grant^)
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
