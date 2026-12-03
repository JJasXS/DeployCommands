@echo off
setlocal EnableExtensions EnableDelayedExpansion
title SqlAccountSync SDK Deploy (GitLab)

REM =============================================================================
REM SqlAccountSync SDK Live -- deploy from GitLab branch master
REM (master is ahead of sdk-conversion and includes YHang Balance Sheet Date-To-only fix)
REM Double-click OK -- auto-elevates. Collects .env FIRST (Notepad), then deploy.
REM
REM Runs as a Scheduled Task at user logon (NOT LocalSystem service) so SQL
REM Account COM / SQLAcc.BizApp works reliably.
REM
REM Required .env keys (runtime AWS auth = access keys below; no aws login):
REM   TENANT_CODE
REM   TENANT_BOOTSTRAP_API_URL
REM   AWS_REGION
REM   AWS_ACCESS_KEY_ID
REM   AWS_SECRET_ACCESS_KEY
REM Optional:
REM   APP_MODE=dev|prod
REM =============================================================================

set "APP_NAME=SqlAccountSync"
set "TASK_NAME=SqlAccountSync-SDK"
set "EXE_NAME=SqlAccountSync.exe"
set "REPO_URL=https://gitlabsvr.oneclickclouds.com/softwaredevelopment/multiDBSync.git"
set "GIT_BRANCH=master"
set "CSPROJ=src\SqlAccountSync\SqlAccountSync.csproj"

set "WORK_DIR=C:\Source\SqlAccountSync"
set "APP_DIR=C:\Apps\SqlAccountSync\publish"
set "STAGE_DIR=C:\Apps\SqlAccountSync\publish-new"
set "OLD_DIR=C:\Apps\SqlAccountSync\publish-old"
set "HTTP_PORT=5030"
set "ENV_PREP=%TEMP%\SqlAccountSync-SDK.env.prepared"
set "ENV_BACKUP=%TEMP%\SqlAccountSync-SDK.env.backup"
set "FW_RULE_NAME=SqlAccountSync %HTTP_PORT%"
set "TASK_XML=%TEMP%\SqlAccountSync-SDK-task.xml"
set "DEPLOYED_COMMIT="

REM --- Auto-elevate ---
net session >nul 2>&1
if errorlevel 1 (
  echo.
  echo This window is not Administrator.
  echo Requesting UAC elevation -- click YES...
  echo.
  (
    echo Set sh = CreateObject^("Shell.Application"^)
    echo sh.ShellExecute "cmd.exe", "/k cd /d ""%~dp0"" ^& call ""%~f0""", "%~dp0", "runas", 1
  ) > "%TEMP%\elevate_sqlaccountsync_sdk.vbs"
  wscript //nologo "%TEMP%\elevate_sqlaccountsync_sdk.vbs"
  if errorlevel 1 (
    echo ERROR: Could not request elevation.
    echo Right-click this file -^> Run as administrator
    pause
    exit /b 1
  )
  echo If no Admin window appeared, right-click and choose "Run as administrator".
  pause
  exit /b 0
)

cd /d "%~dp0"
echo.
echo [%DATE% %TIME%] SqlAccountSync SDK deploy GitLab (Administrator)
echo Branch: %GIT_BRANCH%
echo Script: %~f0
echo.

if not exist "C:\Temp" mkdir "C:\Temp"

echo ========== STEP 0 / ENV ==========
echo Fill these values, Save, then CLOSE Notepad:
echo   TENANT_CODE=...
echo   TENANT_BOOTSTRAP_API_URL=https://...execute-api.../proacc-tenant-config-api
echo   AWS_REGION=ap-southeast-1
echo   AWS_ACCESS_KEY_ID=...
echo   AWS_SECRET_ACCESS_KEY=...
echo   ASPNETCORE_URLS=http://0.0.0.0:%HTTP_PORT%
echo   APP_MODE=prod  ^(email OTP only, use this on the server^)
echo                  APP_MODE=dev shows the code on the login page to anyone
echo.

if exist "%APP_DIR%\.env" (
  copy /Y "%APP_DIR%\.env" "%ENV_PREP%" >nul
  echo Prefill: copied from %APP_DIR%\.env
) else if exist "%ENV_BACKUP%" (
  copy /Y "%ENV_BACKUP%" "%ENV_PREP%" >nul
  echo Prefill: copied from %ENV_BACKUP%
) else (
  (
    echo # SqlAccountSync SDK Live
    echo TENANT_CODE=
    echo TENANT_BOOTSTRAP_API_URL=
    echo AWS_REGION=ap-southeast-1
    echo AWS_ACCESS_KEY_ID=
    echo AWS_SECRET_ACCESS_KEY=
    echo ASPNETCORE_URLS=http://0.0.0.0:5030
    echo APP_MODE=prod
    echo AllowedHosts=mdbsync.oneclickclouds.com;localhost;127.0.0.1
    echo.
    echo # LAN IPs + PC name are auto-added to AllowedHosts at startup - do not hardcode 192.168.x.x
    echo # Optional central Firebird control DB
    echo # CentralDb__Path=C:/SQLData/SqlAccountSync/SYNC.FDB
    echo # CENTRAL_FB_MASTERKEY=masterkey
  ) > "%ENV_PREP%"
  echo Prefill: new template created
)

REM Existing .env copies won't have new keys — append APP_MODE if missing
findstr /B /I /C:"APP_MODE=" "%ENV_PREP%" >nul 2>&1
if errorlevel 1 (
  echo.>> "%ENV_PREP%"
  echo # Login OTP: APP_MODE=dev shows code on page; prod = email only>> "%ENV_PREP%"
  echo APP_MODE=prod>> "%ENV_PREP%"
  echo Added missing APP_MODE=prod to .env prefill
)

notepad "%ENV_PREP%"

set "ENV_VALIDATOR=%~dp0validate-env.ps1"
if not exist "%ENV_VALIDATOR%" (
  echo ERROR: validate-env.ps1 not found next to this script.
  goto :fail
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%ENV_VALIDATOR%" -EnvPath "%ENV_PREP%"
if errorlevel 1 (
  echo .env is incomplete. Fix values and run again.
  goto :fail
)
copy /Y "%ENV_PREP%" "%ENV_BACKUP%" >nul
copy /Y "%ENV_PREP%" "C:\Temp\SqlAccountSync-SDK.env.backup" >nul

echo.
echo ========== STEP 0b / Windows user for scheduled task ==========
echo Using the Windows account that launched this elevated deploy ^(no typing needed^).
echo Do NOT use SQL Account ADMIN / email addresses — those are not Windows SIDs.
set "TASK_USER=%USERDOMAIN%\%USERNAME%"
if /I "%USERDOMAIN%"=="%COMPUTERNAME%" set "TASK_USER=%USERNAME%"
echo Using task user: %TASK_USER%
echo.

echo ========== PREFLIGHT: SQL Account COM ==========
reg query "HKCR\SQLAcc.BizApp\CLSID" >nul 2>&1
if errorlevel 1 (
  echo ERROR: SQLAcc.BizApp is not registered.
  echo Install SQL Account, or run: SQLACC.exe /regserver
  goto :fail
)
echo COM ProgID SQLAcc.BizApp: OK
echo AWS: using AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY from .env ^(no aws login^)

where git >nul 2>&1
if errorlevel 1 (
  winget install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements
)
set "PATH=%PATH%;%ProgramFiles%\Git\cmd;%ProgramFiles%\dotnet;%ProgramFiles(x86)%\dotnet"
set "DOTNET_EXE=%ProgramFiles%\dotnet\dotnet.exe"
if not exist "%DOTNET_EXE%" set "DOTNET_EXE=%ProgramFiles(x86)%\dotnet\dotnet.exe"
REM MDB-T03: build/publish needs .NET 10 SDK. Self-contained publish embeds the runtime in the app;
REM also ensure ASP.NET Core 10 runtime is present for diagnostics / non-SC tools.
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
  echo ERROR: dotnet.exe not found. Install .NET 10 SDK then retry.
  goto :fail
)
"%DOTNET_EXE%" --list-sdks 2>nul | findstr /R "^10\." >nul
if errorlevel 1 (
  echo ERROR: .NET 10 SDK not installed. Install Microsoft.DotNet.SDK.10 then retry.
  goto :fail
)
echo Using: %DOTNET_EXE% ^(need SDK 10.x for net10.0-windows^)

echo [0/10] Firewall allow inbound TCP %HTTP_PORT%...
netsh advfirewall firewall show rule name="%FW_RULE_NAME%" >nul 2>&1
if errorlevel 1 (
  netsh advfirewall firewall add rule name="%FW_RULE_NAME%" dir=in action=allow protocol=TCP localport=%HTTP_PORT%
)

REM Clone and publish first. The running app is only touched after the build succeeds.
echo [1/10] Clear old build folders ^(running app is left alone^)...
if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
if exist "%STAGE_DIR%" rmdir /s /q "%STAGE_DIR%"
if exist "%OLD_DIR%" rmdir /s /q "%OLD_DIR%"
if exist "%WORK_DIR%" (
  echo ERROR: could not clear %WORK_DIR%. Close anything using it and run again.
  goto :fail
)
if exist "%STAGE_DIR%" (
  echo ERROR: could not clear %STAGE_DIR%. Close anything using it and run again.
  goto :fail
)
if not exist "C:\Source" mkdir "C:\Source"
if not exist "C:\Apps\SqlAccountSync" mkdir "C:\Apps\SqlAccountSync"

echo [2/10] Clone latest GitLab branch %GIT_BRANCH% ^(fresh tip, not a local pull^)...
git clone --depth 1 --single-branch -b %GIT_BRANCH% "%REPO_URL%" "%WORK_DIR%"
if errorlevel 1 (
  echo ERROR: git clone failed. Push branch %GIT_BRANCH% to GitLab first.
  goto :fail
)
if not exist "%WORK_DIR%\%CSPROJ%" (
  echo ERROR: clone missing %CSPROJ%
  goto :fail
)
for /f "usebackq delims=" %%H in (`git -C "%WORK_DIR%" rev-parse --short HEAD`) do set "DEPLOYED_COMMIT=%%H"
echo Deploying this commit:
git -C "%WORK_DIR%" log -1 --date=iso --format="  %%h  %%ad  %%s"

echo [3/10] Publish self-contained win-x64 to %STAGE_DIR%...
pushd "%WORK_DIR%"
if exist "src\SqlAccountSync\bin" rmdir /s /q "src\SqlAccountSync\bin"
if exist "src\SqlAccountSync\obj" rmdir /s /q "src\SqlAccountSync\obj"
"%DOTNET_EXE%" restore "%CSPROJ%" --force
if errorlevel 1 (
  popd
  echo ERROR: dotnet restore failed. The running app was not changed.
  goto :fail
)
"%DOTNET_EXE%" publish "%CSPROJ%" -c Release -r win-x64 --self-contained true --force -o "%STAGE_DIR%" /p:RazorCompileOnBuild=true /p:BuildProjectReferences=true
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
(
  echo branch=%GIT_BRANCH%
  echo commit=%DEPLOYED_COMMIT%
  echo deployed_utc=%DATE% %TIME%
  echo script=%~f0
) > "%STAGE_DIR%\DEPLOYED_COMMIT.txt"

echo [4/10] Stop the running app and old Windows service ^(API mode^) if present...
sc query "%APP_NAME%" >nul 2>&1
if not errorlevel 1 (
  sc stop "%APP_NAME%" >nul 2>&1
  timeout /t 4 /nobreak >nul
  sc config "%APP_NAME%" start= disabled >nul 2>&1
  echo   Service %APP_NAME% stopped and disabled ^(SDK uses scheduled task instead^).
)
schtasks /End /TN "%TASK_NAME%" >nul 2>&1
taskkill /F /IM "%EXE_NAME%" >nul 2>&1
echo   Freeing port %HTTP_PORT%...
for /f "tokens=5" %%P in ('netstat -ano ^| findstr ":%HTTP_PORT%" ^| findstr LISTENING') do (
  echo   Ending PID %%P
  taskkill /F /PID %%P >nul 2>&1
)
timeout /t 2 /nobreak >nul

echo [5/10] Swap in the new build...
if exist "%APP_DIR%" ren "%APP_DIR%" "publish-old"
if exist "%APP_DIR%" (
  echo ERROR: could not move the old app folder, it is still in use.
  schtasks /Run /TN "%TASK_NAME%" >nul 2>&1
  goto :fail
)
ren "%STAGE_DIR%" "publish"
if errorlevel 1 (
  echo ERROR: could not move the new build into place. Restoring the old app.
  ren "%OLD_DIR%" "publish"
  schtasks /Run /TN "%TASK_NAME%" >nul 2>&1
  goto :fail
)
if exist "%OLD_DIR%" rmdir /s /q "%OLD_DIR%"

echo [6/10] Install .env...
copy /Y "%ENV_PREP%" "%APP_DIR%\.env" >nul
if not exist "%APP_DIR%\DEPLOYED_COMMIT.txt" (
  echo ERROR: DEPLOYED_COMMIT.txt missing after swap - publish folder may be stale.
  goto :fail
)

echo [7/10] Register scheduled task %TASK_NAME% ^(At log on, highest privileges^)...
schtasks /Delete /TN "%TASK_NAME%" /F >nul 2>&1
(
  echo ^<?xml version="1.0" encoding="UTF-16"?^>
  echo ^<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task"^>
  echo   ^<RegistrationInfo^>^<Description^>SqlAccountSync SDK Live ^(COM^)^</Description^>^</RegistrationInfo^>
  echo   ^<Triggers^>^<LogonTrigger^>^<Enabled^>true^</Enabled^>^<UserId^>%TASK_USER%^</UserId^>^</LogonTrigger^>^</Triggers^>
  echo   ^<Principals^>^<Principal id="Author"^>^<UserId^>%TASK_USER%^</UserId^>^<LogonType^>InteractiveToken^</LogonType^>^<RunLevel^>HighestAvailable^</RunLevel^>^</Principal^>^</Principals^>
  echo   ^<Settings^>^<MultipleInstancesPolicy^>IgnoreNew^</MultipleInstancesPolicy^>^<DisallowStartIfOnBatteries^>false^</DisallowStartIfOnBatteries^>^<StopIfGoingOnBatteries^>false^</StopIfGoingOnBatteries^>^<AllowHardTerminate^>true^</AllowHardTerminate^>^<StartWhenAvailable^>true^</StartWhenAvailable^>^<RunOnlyIfNetworkAvailable^>false^</RunOnlyIfNetworkAvailable^>^<IdleSettings^>^<StopOnIdleEnd^>false^</StopOnIdleEnd^>^<RestartOnIdle^>false^</RestartOnIdle^>^</IdleSettings^>^<AllowStartOnDemand^>true^</AllowStartOnDemand^>^<Enabled^>true^</Enabled^>^<Hidden^>true^</Hidden^>^<RunOnlyIfIdle^>false^</RunOnlyIfIdle^>^<WakeToRun^>false^</WakeToRun^>^<ExecutionTimeLimit^>PT0S^</ExecutionTimeLimit^>^<Priority^>7^</Priority^>^<RestartOnFailure^>^<Interval^>PT1M^</Interval^>^<Count^>3^</Count^>^</RestartOnFailure^>^</Settings^>
  echo   ^<Actions Context="Author"^>^<Exec^>^<Command^>%APP_DIR%\%EXE_NAME%^</Command^>^<WorkingDirectory^>%APP_DIR%^</WorkingDirectory^>^</Exec^>^</Actions^>
  echo ^</Task^>
) > "%TASK_XML%"
schtasks /Create /TN "%TASK_NAME%" /XML "%TASK_XML%" /F
if errorlevel 1 (
  echo XML import failed; trying /RU /RL HIGHEST...
  schtasks /Create /TN "%TASK_NAME%" /TR "\"%APP_DIR%\%EXE_NAME%\"" /SC ONLOGON /RU "%TASK_USER%" /RL HIGHEST /F
  if errorlevel 1 (
    echo ERROR: could not create scheduled task.
    goto :fail
  )
)

echo [8/10] Start task now...
schtasks /Run /TN "%TASK_NAME%"
timeout /t 8 /nobreak >nul

echo [9/10] Cleanup clone...
cd /d C:\
if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"

echo [10/10] Verify...
echo.
echo ========== VERIFY ==========
schtasks /Query /TN "%TASK_NAME%" /V /FO LIST | findstr /I "TaskName Status Logon Mode Run As User Task To Run"
echo.
tasklist | findstr /I "%EXE_NAME%"
echo.
echo Listening on %HTTP_PORT%:
netstat -ano | findstr ":%HTTP_PORT%" | findstr LISTENING
echo.
echo Deployed commit file:
type "%APP_DIR%\DEPLOYED_COMMIT.txt"
echo.
powershell -NoProfile -Command "try { (Invoke-WebRequest -UseBasicParsing http://127.0.0.1:%HTTP_PORT%/health).Content } catch { $_.Exception.Message }"
echo.
echo Browser (this PC): http://127.0.0.1:%HTTP_PORT%/
echo Balance Sheet should show Date To only ^(no Date From^) after this master deploy.
echo.
echo ========== LAN access (other PCs on same network) ==========
powershell -NoProfile -Command "$port=%HTTP_PORT%; $ips = Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.PrefixOrigin -ne 'WellKnown' } | Select-Object -ExpandProperty IPAddress -Unique; if (-not $ips) { Write-Host '  (no LAN IPv4 found)' }; foreach ($ip in $ips) { Write-Host ('  Server IP : ' + $ip); Write-Host ('  LAN URL   : http://{0}:{1}/Login' -f $ip, $port) }; Write-Host ('  PC name   : ' + $env:COMPUTERNAME); Write-Host ('  Name URL  : http://{0}:{1}/Login' -f $env:COMPUTERNAME, $port)"
echo.
echo ========== Windows Firewall ==========
powershell -NoProfile -Command "$port=%HTTP_PORT%; $ruleName='SqlAccountSync ' + $port; Get-NetFirewallProfile | ForEach-Object { $state = if ($_.Enabled) { 'ON' } else { 'OFF' }; Write-Host ('  ' + $_.Name + ' profile : Firewall ' + $state) }; $rule = Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue | Select-Object -First 1; if (-not $rule) { Write-Host ('  Port ' + $port + ' rule  : MISSING (LAN may be blocked if Firewall ON)') } else { $enabled = if ($rule.Enabled -eq 'True') { 'ENABLED' } else { 'DISABLED' }; Write-Host ('  Port ' + $port + ' rule  : ' + $enabled + ' (' + $rule.DisplayName + ')') }"
echo LAN works with Firewall ON when the port %HTTP_PORT% rule is ENABLED ^(rule is added earlier in this deploy^).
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
