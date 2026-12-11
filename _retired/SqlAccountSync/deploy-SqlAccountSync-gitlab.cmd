@echo off
setlocal EnableExtensions EnableDelayedExpansion
title SqlAccountSync Deploy (GitLab)

REM =============================================================================
REM SqlAccountSync (multiDBSync) -- full Windows deploy from GitLab
REM Double-click OK -- auto-elevates. Collects .env FIRST (Notepad), then deploy.
REM
REM Required .env keys:
REM   TENANT_CODE
REM   TENANT_BOOTSTRAP_API_URL
REM   AWS_REGION
REM   AWS_ACCESS_KEY_ID
REM   AWS_SECRET_ACCESS_KEY
REM
REM ASPNETCORE_URLS must stay in .env so the Windows service listens on 5030
REM (launchSettings.json is not used by sc create).
REM
REM Keep validate-env.ps1 in the SAME folder as this .cmd
REM =============================================================================

REM ------------ EDIT FOR EACH CLIENT ------------
set "APP_NAME=SqlAccountSync"
set "EXE_NAME=SqlAccountSync.exe"
REM SSH form (often blocked on port 22): git@gitlabsvr.oneclickclouds.com:softwaredevelopment/multiDBSync.git
set "REPO_URL=https://gitlabsvr.oneclickclouds.com/softwaredevelopment/multiDBSync.git"
set "GIT_BRANCH=master"
set "CSPROJ=src\SqlAccountSync\SqlAccountSync.csproj"

set "WORK_DIR=C:\Source\SqlAccountSync"
set "APP_DIR=C:\Apps\SqlAccountSync\publish"
set "STAGE_DIR=C:\Apps\SqlAccountSync\publish-new"
set "OLD_DIR=C:\Apps\SqlAccountSync\publish-old"
set "SDK_TASK_NAME=SqlAccountSync-SDK"
set "HTTP_PORT=5030"
set "ENV_PREP=%TEMP%\SqlAccountSync.env.prepared"
set "ENV_BACKUP=%TEMP%\SqlAccountSync.env.backup"
set "FW_RULE_NAME=SqlAccountSync %HTTP_PORT%"
set "DEPLOYED_COMMIT="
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
  ) > "%TEMP%\elevate_sqlaccountsync.vbs"
  wscript //nologo "%TEMP%\elevate_sqlaccountsync.vbs"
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
echo [%DATE% %TIME%] SqlAccountSync deploy GitLab (Administrator)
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
echo Keep ASPNETCORE_URLS=http://0.0.0.0:%HTTP_PORT% so the service binds correctly.
echo Tip: AWS keys are usually the same for every client; only TENANT_CODE changes.
echo.

if exist "%APP_DIR%\.env" (
  copy /Y "%APP_DIR%\.env" "%ENV_PREP%" >nul
  echo Prefill: copied from %APP_DIR%\.env
) else if exist "%ENV_BACKUP%" (
  copy /Y "%ENV_BACKUP%" "%ENV_PREP%" >nul
  echo Prefill: copied from %ENV_BACKUP%
) else if exist "C:\Temp\SqlAccountSync.env.backup" (
  copy /Y "C:\Temp\SqlAccountSync.env.backup" "%ENV_PREP%" >nul
  echo Prefill: copied from C:\Temp\SqlAccountSync.env.backup
) else (
  (
    echo # SqlAccountSync / multiDBSync - tenant API URL no longer defaults in appsettings.json
    echo TENANT_CODE=
    echo TENANT_BOOTSTRAP_API_URL=
    echo AWS_REGION=ap-southeast-1
    echo AWS_ACCESS_KEY_ID=
    echo AWS_SECRET_ACCESS_KEY=
    echo ASPNETCORE_URLS=http://0.0.0.0:5030
    echo.
    echo # Optional central Firebird control DB ^(app starts without it; /health still works^)
    echo # CentralDb__Path=C:/SQLData/SqlAccountSync/SYNC.FDB
    echo # CENTRAL_FB_MASTERKEY=masterkey
  ) > "%ENV_PREP%"
  echo Prefill: new template created
)

echo.
echo Opening Notepad: %ENV_PREP%
echo After you Save and Close Notepad, deploy continues...
echo.
notepad "%ENV_PREP%"

set "ENV_VALIDATOR=%~dp0validate-env.ps1"
if not exist "%ENV_VALIDATOR%" set "ENV_VALIDATOR=C:\Temp\validate-SqlAccountSync-env.ps1"
if not exist "%ENV_VALIDATOR%" (
  echo ERROR: validate-env.ps1 not found next to this script or in C:\Temp.
  echo Put validate-env.ps1 in the SAME folder as this .cmd
  goto :fail
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%ENV_VALIDATOR%" -EnvPath "%ENV_PREP%"
if errorlevel 1 (
  echo.
  echo .env is incomplete. Fix the required values and run this script again.
  goto :fail
)

copy /Y "%ENV_PREP%" "%ENV_BACKUP%" >nul
copy /Y "%ENV_PREP%" "C:\Temp\SqlAccountSync.env.backup" >nul
echo Env saved. Starting deploy...
echo.

where git >nul 2>&1
if errorlevel 1 (
  echo Installing Git via winget...
  winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements
)
set "PATH=%PATH%;%ProgramFiles%\Git\cmd;%ProgramFiles%\dotnet;%ProgramFiles(x86)%\dotnet"
where git >nul 2>&1
if errorlevel 1 (
  echo ERROR: Git still not in PATH. Open a new Admin CMD and retry.
  goto :fail
)
REM Prefer real SDK exe (avoids a repo-local dotnet.cmd swallowing control).
set "DOTNET_EXE=%ProgramFiles%\dotnet\dotnet.exe"
if not exist "%DOTNET_EXE%" set "DOTNET_EXE=%ProgramFiles(x86)%\dotnet\dotnet.exe"
REM MDB-T03: require .NET 10 SDK + ASP.NET Core 10 runtime.
"%DOTNET_EXE%" --list-sdks 2>nul | findstr /R "^10\." >nul
if errorlevel 1 (
  echo Installing .NET 10 SDK via winget ^(MDB-T03^)...
  winget install --id Microsoft.DotNet.SDK.10 -e --source winget --accept-package-agreements --accept-source-agreements
  set "PATH=%PATH%;%ProgramFiles%\dotnet;%ProgramFiles(x86)%\dotnet"
  set "DOTNET_EXE=%ProgramFiles%\dotnet\dotnet.exe"
  if not exist "%DOTNET_EXE%" set "DOTNET_EXE=%ProgramFiles(x86)%\dotnet\dotnet.exe"
)
"%DOTNET_EXE%" --list-runtimes 2>nul | findstr /I "Microsoft.AspNetCore.App 10." >nul
if errorlevel 1 (
  echo Installing ASP.NET Core 10 Runtime via winget ^(MDB-T03^)...
  winget install --id Microsoft.DotNet.AspNetCore.10 -e --source winget --accept-package-agreements --accept-source-agreements
)
if not exist "%DOTNET_EXE%" (
  echo ERROR: dotnet.exe not found under Program Files. Install .NET 10 SDK then retry.
  goto :fail
)
"%DOTNET_EXE%" --list-sdks 2>nul | findstr /R "^10\." >nul
if errorlevel 1 (
  echo ERROR: .NET 10 SDK not installed. Install Microsoft.DotNet.SDK.10 then retry.
  goto :fail
)
echo Using: %DOTNET_EXE% ^(SDK 10.x / net10.0^)

echo [0/12] Firewall allow inbound TCP %HTTP_PORT%...
netsh advfirewall firewall show rule name="%FW_RULE_NAME%" >nul 2>&1
if errorlevel 1 (
  netsh advfirewall firewall add rule name="%FW_RULE_NAME%" dir=in action=allow protocol=TCP localport=%HTTP_PORT%
) else (
  echo   Rule already exists: %FW_RULE_NAME%
)

REM Build into a staging folder first. Running app is only stopped after publish succeeds.
echo [1/12] Clear old build folders ^(running app left alone until swap^)...
if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if exist "%STAGE_DIR%" rmdir /s /q "%STAGE_DIR%"
if exist "%OLD_DIR%" rmdir /s /q "%OLD_DIR%"
if exist "%WORK_DIR%" (
  echo ERROR: could not clear %WORK_DIR%. Close Explorer / locks and run again.
  goto :fail
)
if exist "%STAGE_DIR%" (
  echo ERROR: could not clear %STAGE_DIR%. Close Explorer / locks and run again.
  goto :fail
)
if not exist "C:\Source" mkdir "C:\Source"
if not exist "C:\Apps\SqlAccountSync" mkdir "C:\Apps\SqlAccountSync"

echo [2/12] Clone latest GitLab branch %GIT_BRANCH% ^(fresh tip, not a local pull^)...
echo   URL: %REPO_URL%
git clone --depth 1 --single-branch -b %GIT_BRANCH% "%REPO_URL%" "%WORK_DIR%"
if errorlevel 1 (
  echo ERROR: git clone failed.
  goto :fail
)
if not exist "%WORK_DIR%\%CSPROJ%" (
  echo ERROR: clone missing %CSPROJ%
  echo The cloned repo is probably the WRONG project. Folder contents:
  dir "%WORK_DIR%"
  goto :fail
)
for /f "usebackq delims=" %%H in (`git -C "%WORK_DIR%" rev-parse --short HEAD`) do set "DEPLOYED_COMMIT=%%H"
echo Deploying this commit:
git -C "%WORK_DIR%" log -1 --date=iso --format="  %%h  %%ad  %%s"
if /I not "%GIT_BRANCH%"=="master" (
  echo WARNING: this script should deploy master. Current GIT_BRANCH=%GIT_BRANCH%
)

echo [3/12] Clean + publish self-contained win-x64 to staging...
pushd "%WORK_DIR%"
if exist "src\SqlAccountSync\bin" rmdir /s /q "src\SqlAccountSync\bin"
if exist "src\SqlAccountSync\obj" rmdir /s /q "src\SqlAccountSync\obj"
"%DOTNET_EXE%" restore "%CSPROJ%" --force
if errorlevel 1 (
  popd
  echo ERROR: dotnet restore failed. Running app was not changed.
  goto :fail
)
"%DOTNET_EXE%" publish "%CSPROJ%" -c Release -r win-x64 --self-contained true --force -o "%STAGE_DIR%" /p:RazorCompileOnBuild=true /p:BuildProjectReferences=true
if errorlevel 1 (
  popd
  echo ERROR: dotnet publish failed. Running app was not changed.
  goto :fail
)
popd
if not exist "%STAGE_DIR%\%EXE_NAME%" (
  echo ERROR: %EXE_NAME% missing after publish. Running app was not changed.
  goto :fail
)
(
  echo branch=%GIT_BRANCH%
  echo commit=%DEPLOYED_COMMIT%
  echo deployed_utc=%DATE% %TIME%
  echo script=%~f0
) > "%STAGE_DIR%\DEPLOYED_COMMIT.txt"

echo [4/12] Stop Windows service and SDK scheduled task ^(so old process cannot keep serving^)...
sc query "%APP_NAME%" >nul 2>&1
if not errorlevel 1 (
  sc stop "%APP_NAME%" >nul 2>&1
  timeout /t 4 /nobreak >nul
)
schtasks /Query /TN "%SDK_TASK_NAME%" >nul 2>&1
if not errorlevel 1 (
  echo   Ending / disabling scheduled task %SDK_TASK_NAME%...
  schtasks /End /TN "%SDK_TASK_NAME%" >nul 2>&1
  schtasks /Change /TN "%SDK_TASK_NAME%" /DISABLE >nul 2>&1
)
taskkill /F /IM "%EXE_NAME%" >nul 2>&1

echo [5/12] Free port %HTTP_PORT%...
for /f "tokens=5" %%P in ('netstat -ano ^| findstr ":%HTTP_PORT%" ^| findstr LISTENING') do (
  echo   Ending PID %%P
  taskkill /F /PID %%P >nul 2>&1
)
timeout /t 2 /nobreak >nul
for /f "tokens=5" %%P in ('netstat -ano ^| findstr ":%HTTP_PORT%" ^| findstr LISTENING') do (
  echo ERROR: port %HTTP_PORT% still held by PID %%P after stop. Close it and retry.
  goto :fail
)

echo [6/12] Swap staging build into %APP_DIR%...
if exist "%APP_DIR%" ren "%APP_DIR%" "publish-old"
if exist "%APP_DIR%" (
  echo ERROR: could not move the old app folder; it is still in use.
  goto :fail
)
ren "%STAGE_DIR%" "publish"
if errorlevel 1 (
  echo ERROR: could not move the new build into place.
  if exist "%OLD_DIR%" ren "%OLD_DIR%" "publish"
  goto :fail
)
if exist "%OLD_DIR%" rmdir /s /q "%OLD_DIR%"
if exist "%OLD_DIR%" (
  echo WARNING: could not delete %OLD_DIR% - remove it manually later.
)

echo [7/12] Install prepared .env...
copy /Y "%ENV_PREP%" "%APP_DIR%\.env" >nul
if not exist "%APP_DIR%\.env" (
  echo ERROR: failed to write %APP_DIR%\.env
  goto :fail
)
if not exist "%APP_DIR%\DEPLOYED_COMMIT.txt" (
  echo ERROR: DEPLOYED_COMMIT.txt missing after swap - publish folder may be stale.
  goto :fail
)

echo [8/12] Register Windows Service...
call :EnsureService
if errorlevel 1 (
  echo ERROR: could not register the Windows service.
  echo Close services.msc if it is open, then run this script again.
  echo If it still says marked for deletion, reboot once and run it again.
  goto :fail
)

echo [9/12] Start service...
sc start "%APP_NAME%"
timeout /t 8 /nobreak >nul

echo [10/12] Cleanup clone...
cd /d C:\
if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"

echo [11/12] Verify process / port...
echo.
echo ========== VERIFY ==========
sc query "%APP_NAME%"
echo.
tasklist | findstr /I "%EXE_NAME%"
echo.
echo Listening on %HTTP_PORT%:
netstat -ano | findstr ":%HTTP_PORT%" | findstr LISTENING
echo.
dir "%APP_DIR%\*.exe"
echo.
if exist "%APP_DIR%\%EXE_NAME%" (echo EXE: OK) else (echo EXE: MISSING)
if exist "%APP_DIR%\.env" (echo .env: OK) else (echo .env: MISSING)
echo Deployed commit file:
type "%APP_DIR%\DEPLOYED_COMMIT.txt"
echo.

echo [12/12] Health check...
powershell -NoProfile -Command "try { $r = Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:%HTTP_PORT%/health' -TimeoutSec 20; Write-Host ('Health HTTP ' + [int]$r.StatusCode + ': ' + $r.Content); if ([int]$r.StatusCode -ge 400) { exit 1 } } catch { Write-Host ('ERROR health check failed: ' + $_.Exception.Message); exit 1 }"
if errorlevel 1 (
  echo ERROR: service started but /health failed. Check Event Viewer / logs under %APP_DIR%.
  goto :fail
)

echo.
echo Browser: http://127.0.0.1:%HTTP_PORT%/
echo Health:  http://127.0.0.1:%HTTP_PORT%/health
echo Balance Sheet ^(Date To only after YH fix^): http://127.0.0.1:%HTTP_PORT%/Reports/BalanceSheet
echo.
echo If mdbsync.oneclickclouds.com still shows Date From, hard-refresh or open without dateFrom= in the URL.
echo.
start "" "http://127.0.0.1:%HTTP_PORT%/"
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

:EnsureService
sc query "%APP_NAME%" >nul 2>&1
if errorlevel 1 goto :CreateService
sc config "%APP_NAME%" binPath= "\"%APP_DIR%\%EXE_NAME%\"" start= auto >nul 2>&1
if not errorlevel 1 goto :DescribeService
echo   Service is marked for deletion. Waiting for Windows to release it...
for /L %%I in (1,1,30) do (
  sc query "%APP_NAME%" >nul 2>&1
  if errorlevel 1 goto :CreateService
  timeout /t 2 /nobreak >nul
)
sc query "%APP_NAME%" >nul 2>&1
if errorlevel 1 goto :CreateService
exit /b 1

:CreateService
sc create "%APP_NAME%" binPath= "\"%APP_DIR%\%EXE_NAME%\"" start= auto
if errorlevel 1 exit /b 1

:DescribeService
sc description "%APP_NAME%" "SQL Account Sync Background Service" >nul 2>&1
sc failure "%APP_NAME%" reset= 86400 actions= restart/60000/restart/60000/restart/60000 >nul 2>&1
exit /b 0
