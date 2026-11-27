@echo off
setlocal EnableExtensions EnableDelayedExpansion
title ProAcc eScan Deploy (GitLab)

REM =============================================================================
REM ProAcc eScan (ProAccScanner) -- full Windows deploy from GitLab
REM Double-click OK -- auto-elevates. Collects .env FIRST (Notepad), then deploy.
REM
REM Required .env keys:
REM   TENANT_CODE
REM   TENANT_BOOTSTRAP_API_URL
REM   AWS_REGION
REM   AWS_ACCESS_KEY_ID
REM   AWS_SECRET_ACCESS_KEY
REM
REM Keep validate-env.ps1 and set-sdk-env.ps1 in the SAME folder as this .cmd
REM
REM Saves go through the SQL Account SDK. The build is prepared beside the running app
REM and must sign in to SQL Account as LocalSystem (the service account) before the
REM running app is touched. rollback-eScan.cmd restores the previous build.
REM =============================================================================

REM ------------ EDIT FOR EACH CLIENT ------------
set "APP_NAME=ProAccScanner"
set "EXE_NAME=FirebirdWeb.exe"
REM SSH form (often blocked): git@gitlabsvr.oneclickclouds.com:softwaredevelopment/ProAccScanner.git
set "REPO_URL=https://gitlabsvr.oneclickclouds.com/softwaredevelopment/ProAccScanner.git"
set "GIT_BRANCH=main"
set "CSPROJ=FirebirdWeb.csproj"

set "WORK_DIR=C:\Source\ProAccScanner"
set "APP_DIR=C:\Apps\ProAccScanner"
set "STAGE_DIR=C:\Apps\ProAccScanner-new"
set "PREV_DIR=C:\Apps\ProAccScanner-previous"
set "CHECK_TASK=ProAccScanner-SdkCheck"
set "HTTP_PORT=8443"
set "ENV_PREP=%TEMP%\ProAccScanner.env.prepared"
set "ENV_BACKUP=%TEMP%\ProAccScanner.env.backup"
set "FW_RULE_NAME=eScan %HTTP_PORT%"
REM ----------------------------------------------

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
  ) > "%TEMP%\elevate_escan.vbs"
  wscript //nologo "%TEMP%\elevate_escan.vbs"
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
echo [%DATE% %TIME%] eScan deploy GitLab (Administrator)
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
echo.
echo Tip: AWS keys are usually the same for every client; only TENANT_CODE changes.
echo.

if exist "%APP_DIR%\.env" (
  copy /Y "%APP_DIR%\.env" "%ENV_PREP%" >nul
  echo Prefill: copied from %APP_DIR%\.env
) else if exist "%ENV_BACKUP%" (
  copy /Y "%ENV_BACKUP%" "%ENV_PREP%" >nul
  echo Prefill: copied from %ENV_BACKUP%
) else if exist "C:\Temp\ProAccScanner.env.backup" (
  copy /Y "C:\Temp\ProAccScanner.env.backup" "%ENV_PREP%" >nul
  echo Prefill: copied from C:\Temp\ProAccScanner.env.backup
) else (
  (
    echo # ProAcc eScan - tenant API URL no longer defaults in appsettings.json
    echo TENANT_CODE=
    echo TENANT_BOOTSTRAP_API_URL=
    echo AWS_REGION=ap-southeast-1
    echo AWS_ACCESS_KEY_ID=
    echo AWS_SECRET_ACCESS_KEY=
  ) > "%ENV_PREP%"
  echo Prefill: new template created
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0set-sdk-env.ps1" -EnvPath "%ENV_PREP%"
if errorlevel 1 (
  echo ERROR: could not set the SDK settings in the .env.
  goto :fail
)

echo.
echo Opening Notepad: %ENV_PREP%
echo After you Save and Close Notepad, deploy continues...
echo.
notepad "%ENV_PREP%"

set "ENV_VALIDATOR=%~dp0validate-env.ps1"
if not exist "%ENV_VALIDATOR%" set "ENV_VALIDATOR=C:\Temp\validate-eScan-env.ps1"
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

copy /Y "%ENV_PREP%" "%ENV_BACKUP%" >nul
copy /Y "%ENV_PREP%" "C:\Temp\ProAccScanner.env.backup" >nul
echo Env saved. Starting deploy...
echo.

where git >nul 2>&1
if errorlevel 1 (
  echo Installing Git via winget...
  winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements
)
where dotnet >nul 2>&1
if errorlevel 1 (
  echo Installing .NET SDK 8 via winget...
  winget install --id Microsoft.DotNet.SDK.8 -e --source winget --accept-package-agreements --accept-source-agreements
)
set "PATH=%PATH%;%ProgramFiles%\Git\cmd;%ProgramFiles%\dotnet;%ProgramFiles(x86)%\dotnet"
where git >nul 2>&1
if errorlevel 1 (
  echo ERROR: Git still not in PATH. Open a new Admin CMD and retry.
  goto :fail
)
where dotnet >nul 2>&1
if errorlevel 1 (
  echo ERROR: dotnet still not in PATH. Open a new Admin CMD and retry.
  goto :fail
)

echo [0/9] Firewall allow inbound TCP %HTTP_PORT%...
netsh advfirewall firewall show rule name="%FW_RULE_NAME%" >nul 2>&1
if errorlevel 1 (
  netsh advfirewall firewall add rule name="%FW_RULE_NAME%" dir=in action=allow protocol=TCP localport=%HTTP_PORT%
) else (
  echo   Rule already exists: %FW_RULE_NAME%
)

echo [1/9] Clear old work folders ^(running app is left alone^)...
if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if exist "%STAGE_DIR%" rmdir /s /q "%STAGE_DIR%"
if exist "%STAGE_DIR%" (
  echo ERROR: could not clear %STAGE_DIR%. Close anything using it and run again.
  goto :fail
)
if not exist "C:\Source" mkdir "C:\Source"

echo [2/9] Clone latest GitLab branch %GIT_BRANCH%...
echo   URL: %REPO_URL%
git clone --depth 1 -b %GIT_BRANCH% "%REPO_URL%" "%WORK_DIR%"
if errorlevel 1 (
  echo ERROR: git clone failed. The running app was not changed.
  goto :fail
)
if not exist "%WORK_DIR%\%CSPROJ%" (
  echo ERROR: clone missing %CSPROJ%. The running app was not changed.
  goto :fail
)
echo Deploying this commit:
git -C "%WORK_DIR%" log -1 --date=iso --format="  %%h  %%ad  %%s"

echo [3/9] Publish self-contained win-x64 to %STAGE_DIR%...
pushd "%WORK_DIR%"
dotnet publish "%CSPROJ%" -c Release -r win-x64 --self-contained true -o "%STAGE_DIR%"
if errorlevel 1 (
  popd
  echo ERROR: dotnet publish failed. The running app was not changed.
  goto :fail
)
popd
if not exist "%STAGE_DIR%\%EXE_NAME%" (
  echo ERROR: %EXE_NAME% missing after publish. The running app was not changed.
  goto :fail
)
copy /Y "%ENV_PREP%" "%STAGE_DIR%\.env" >nul

echo [4/9] Check the SDK sign-in as LocalSystem ^(nothing is saved, up to 3 minutes^)...
schtasks /Create /TN "%CHECK_TASK%" /TR "%STAGE_DIR%\%EXE_NAME% --sdk-check=%STAGE_DIR%\sdk-check.txt" /SC ONCE /ST 23:59 /RU SYSTEM /F >nul
if errorlevel 1 (
  echo ERROR: could not create the check task. The running app was not changed.
  goto :fail
)
schtasks /Run /TN "%CHECK_TASK%" >nul
set /a WAITED=0
:waitcheck
if exist "%STAGE_DIR%\sdk-check.txt" goto :checked
if %WAITED% GEQ 180 goto :checked
timeout /t 5 /nobreak >nul
set /a WAITED+=5
goto :waitcheck
:checked
timeout /t 2 /nobreak >nul
schtasks /End /TN "%CHECK_TASK%" >nul 2>&1
schtasks /Delete /TN "%CHECK_TASK%" /F >nul 2>&1
if not exist "%STAGE_DIR%\sdk-check.txt" (
  echo ERROR: the SDK check did not finish. SQL Account may be waiting on a hidden popup.
  echo The running app was not changed.
  goto :fail
)
type "%STAGE_DIR%\sdk-check.txt"
findstr /B /C:"OK " "%STAGE_DIR%\sdk-check.txt" >nul
if errorlevel 1 (
  echo ERROR: the SDK cannot sign in as the service account. The running app was not changed.
  goto :fail
)

echo [5/9] Stop the running service...
sc query "%APP_NAME%" >nul 2>&1
if not errorlevel 1 sc stop "%APP_NAME%" >nul 2>&1
timeout /t 5 /nobreak >nul
taskkill /F /IM "%EXE_NAME%" >nul 2>&1
for /f "tokens=5" %%P in ('netstat -ano ^| findstr ":%HTTP_PORT%" ^| findstr LISTENING') do (
  echo   Ending PID %%P
  taskkill /F /PID %%P >nul 2>&1
)
timeout /t 2 /nobreak >nul

echo [6/9] Swap in the new build ^(previous build kept in %PREV_DIR%^)...
if exist "%PREV_DIR%" rmdir /s /q "%PREV_DIR%"
if exist "%APP_DIR%" ren "%APP_DIR%" "ProAccScanner-previous"
if exist "%APP_DIR%" (
  echo ERROR: could not move the old app folder, it is still in use.
  sc start "%APP_NAME%" >nul 2>&1
  goto :fail
)
ren "%STAGE_DIR%" "ProAccScanner"
if errorlevel 1 (
  echo ERROR: could not move the new build into place. Restoring the old app.
  ren "%PREV_DIR%" "ProAccScanner"
  sc start "%APP_NAME%" >nul 2>&1
  goto :fail
)

echo [7/9] Windows Service...
sc query "%APP_NAME%" >nul 2>&1
if errorlevel 1 (
  sc create "%APP_NAME%" binPath= "\"%APP_DIR%\%EXE_NAME%\"" start= auto
  if errorlevel 1 (
    echo ERROR: sc create failed.
    goto :fail
  )
)
sc description "%APP_NAME%" "ProAcc eScan / ProAccScanner (ASP.NET Core self-contained)."
sc failure "%APP_NAME%" reset= 86400 actions= restart/60000/restart/60000/restart/60000 >nul 2>&1
sc start "%APP_NAME%"
timeout /t 8 /nobreak >nul

echo [8/9] Cleanup clone...
cd /d C:\
if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"

echo [9/9] Verify...
echo.
echo ========== VERIFY ==========
sc query "%APP_NAME%"
echo.
echo Listening on %HTTP_PORT%:
netstat -ano | findstr ":%HTTP_PORT%" | findstr LISTENING
if errorlevel 1 (
  echo WARNING: nothing is listening on %HTTP_PORT%. Run rollback-eScan.cmd to restore the previous build.
  goto :fail
)
echo.
echo Browser: http://127.0.0.1:%HTTP_PORT%/Login
echo.
start "" "http://127.0.0.1:%HTTP_PORT%/Login"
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
