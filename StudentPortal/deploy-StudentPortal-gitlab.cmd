@echo off
setlocal EnableExtensions EnableDelayedExpansion
title StudentPortal Deploy (GitLab)

REM =============================================================================
REM Music Tuition Portal -- full Windows deploy from GitLab
REM Double-click OK -- auto-elevates. Collects .env FIRST (Notepad), then deploy.
REM
REM Ports:
REM   5000  API + built website (this deploy). Open http://127.0.0.1:5000/
REM   5173  Vite dev page only (run.ps1). Not used by this service.
REM
REM Required .env keys:
REM   ASPNETCORE_URLS=http://0.0.0.0:5000
REM   VITE_API_URL=/api
REM     (same-origin; required for Cloudflare/public hosts - do NOT use 127.0.0.1)
REM   DatabaseProvider=Firebird
REM   SqlAccount__DatabasePath / DbHost / DbPort / DbUser / DbPassword  (Firebird)
REM   SqlAccount__SdkEnabled=true + SdkUsername / SdkPassword / SdkDcfPath / SdkDatabaseName
REM   Jwt__Secret  (optional - leave blank; API creates jwt.key)
REM No SQL Account HTTP API keys (AccessKey/SecretKey) - SDK + local Firebird only.
REM
REM Keep validate-env.ps1 and set-service-env.ps1 in the SAME folder as this .cmd
REM =============================================================================

REM ------------ EDIT FOR EACH CLIENT ------------
set "APP_NAME=StudentPortal"
set "EXE_NAME=MusicTuitionPortal.Api.exe"
set "REPO_URL=https://gitlabsvr.oneclickclouds.com/softwaredevelopment/StudentPortal.git"
set "GIT_BRANCH=main"
set "CSPROJ=backend\MusicTuitionPortal.Api\MusicTuitionPortal.Api.csproj"

set "WORK_DIR=C:\Source\StudentPortal"
set "APP_DIR=C:\Apps\StudentPortal\publish"
set "HTTP_PORT=5000"
set "ENV_PREP=%TEMP%\StudentPortal.env.prepared"
set "ENV_BACKUP=%TEMP%\StudentPortal.env.backup"
set "FW_RULE_NAME=StudentPortal %HTTP_PORT%"
REM ----------------------------------------------

REM Explorer "Run as administrator" uses cmd /c (window closes). Always re-launch with /k --stay.
if /I not "%~1"=="--stay" (
  net session >nul 2>&1
  if errorlevel 1 (
    echo.
    echo This window is not Administrator.
    echo Requesting UAC elevation -- click YES...
    echo A NEW Admin window will open and stay open.
    echo.
    (
      echo Set sh = CreateObject^("Shell.Application"^)
      echo sh.ShellExecute "cmd.exe", "/k cd /d ""%~dp0"" ^& call ""%~f0"" --stay", "%~dp0", "runas", 1
    ) > "%TEMP%\elevate_studentportal_gl.vbs"
    wscript //nologo "%TEMP%\elevate_studentportal_gl.vbs"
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
  start "StudentPortal Deploy" cmd /k cd /d "%~dp0" ^& call "%~f0" --stay
  exit /b 0
)

cd /d "%~dp0"
echo.
echo [%DATE% %TIME%] StudentPortal deploy GitLab (Administrator)
echo Script: %~f0
echo Folder: %~dp0
echo.

if not exist "C:\Temp" mkdir "C:\Temp"

REM =============================================================================
REM STEP 0 -- Enter .env FIRST (Notepad). Deploy starts only after Save + Close.
REM =============================================================================
echo ========== STEP 0 / ENV ==========
echo Fill these values, Save, then CLOSE Notepad:
echo   ASPNETCORE_URLS=http://0.0.0.0:5000
echo   VITE_API_URL=/api
echo   SqlAccount__DatabasePath=C:\eStream\SQLAccounting\DB\ACC-ESTELLA-202612.FDB
echo   SqlAccount__DbPassword=...   ^(Firebird SYSDBA - not SQL Account ADMIN^)
echo   SqlAccount__SdkEnabled=true
echo   SqlAccount__SdkUsername=ADMIN
echo   SqlAccount__SdkPassword=ADMIN
echo   SqlAccount__SdkDcfPath=C:\eStream\SQLAccounting\Share\SQLACC.DCF
echo   SqlAccount__SdkDatabaseName=ACC-ESTELLA-202612.FDB
echo   Jwt__Secret=   ^(optional - leave blank^)
echo.
echo SDK only: no SqlAccount__AccessKey / SecretKey ^(SQL Account HTTP API not used^).
echo Site after deploy: http://127.0.0.1:5000/  ^(public: use Cloudflare to this host^)
echo VITE_API_URL must be /api so browsers call the public host, not localhost.
echo Swagger is off on the service. The page and /api are on port 5000.
echo.

if exist "%APP_DIR%\.env" (
  copy /Y "%APP_DIR%\.env" "%ENV_PREP%" >nul
  echo Prefill: copied from %APP_DIR%\.env
) else if exist "%ENV_BACKUP%" (
  copy /Y "%ENV_BACKUP%" "%ENV_PREP%" >nul
  echo Prefill: copied from %ENV_BACKUP%
) else (
  (
    echo # StudentPortal - Estella / SDK + local Firebird. No SQL Account HTTP API keys.
    echo ASPNETCORE_ENVIRONMENT=Production
    echo ASPNETCORE_URLS=http://0.0.0.0:5000
    echo VITE_API_URL=/api
    echo VITE_APP_NAME=Estella Music Academy
    echo VITE_CENTRE_NAME=Estella Music Academy
    echo CentreName=Estella Music Academy
    echo Cors__AllowedOrigins=https://portal.estellamusic.com,http://127.0.0.1:5000,http://localhost:5000
    echo DatabaseProvider=Firebird
    echo SqlAccount__DatabasePath=C:\eStream\SQLAccounting\DB\ACC-ESTELLA-202612.FDB
    echo SqlAccount__DbHost=localhost
    echo SqlAccount__DbPort=3050
    echo SqlAccount__DbUser=SYSDBA
    echo SqlAccount__DbPassword=masterkey
    echo SqlAccount__SdkEnabled=true
    echo SqlAccount__SdkUsername=ADMIN
    echo SqlAccount__SdkPassword=ADMIN
    echo SqlAccount__SdkDcfPath=C:\eStream\SQLAccounting\Share\SQLACC.DCF
    echo SqlAccount__SdkDatabaseName=ACC-ESTELLA-202612.FDB
    echo SqlAccount__UseSdkForCustomerReads=false
    echo SqlAccount__UseSdkForUserReads=false
    echo SqlAccount__UseSdkForInvoiceReads=false
    echo SqlAccount__UseSdkForSalesOrderReads=false
    echo SqlAccount__UseSdkForSalesOrderWrites=false
    echo SqlAccount__SdkOnlyMode=false
    echo Jwt__Secret=
    echo Jwt__Issuer=MusicTuitionPortal
    echo Jwt__Audience=MusicTuitionPortalUsers
    echo Jwt__ExpiryHours=24
    echo Branding__LogoPath=C:\StudentPortal\Uploads\branding
    echo Auth__ShowLoginPicker=true
    echo APP_MODE=prod
    echo Billplz__Sandbox=true
    echo Billplz__CallbackUrl=https://portal.estellamusic.com/api/payments/billplz/callback
    echo Billplz__RedirectUrl=https://portal.estellamusic.com/api/payments/billplz/redirect
    echo Billplz__FrontendReturnUrl=https://portal.estellamusic.com/parent/invoices
  ) > "%ENV_PREP%"
  echo Created a blank .env template ^(Estella + SDK^).
)

echo Opening Notepad. Save, then CLOSE it to continue.
notepad "%ENV_PREP%"

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0validate-env.ps1" -Path "%ENV_PREP%"
if errorlevel 1 (
  echo.
  echo Fix the .env file and run this script again.
  pause
  exit /b 1
)
copy /Y "%ENV_PREP%" "%ENV_BACKUP%" >nul

REM =============================================================================
REM STEP 1 -- Tools
REM =============================================================================
echo.
echo ========== STEP 1 / TOOLS ==========

REM 32-bit elevated cmd maps ProgramFiles to x86 - use ProgramW6432 for real 64-bit paths.
set "PF64=%ProgramW6432%"
if not defined PF64 set "PF64=C:\Program Files"
set "PATH=%SystemRoot%\System32;%SystemRoot%\System32\WindowsPowerShell\v1.0;%PF64%\Git\cmd;%PF64%\dotnet;%PF64%\nodejs;%LOCALAPPDATA%\Microsoft\WindowsApps;%PATH%"

REM Winget is often only under the interactive user's WindowsApps folder (elevated Admin may differ).
set "WINGET="
where winget >nul 2>&1
if not errorlevel 1 (
  for /f "delims=" %%I in ('where winget 2^>nul') do if not defined WINGET set "WINGET=%%I"
)
if not defined WINGET if exist "%LOCALAPPDATA%\Microsoft\WindowsApps\winget.exe" set "WINGET=%LOCALAPPDATA%\Microsoft\WindowsApps\winget.exe"
if not defined WINGET if exist "%USERPROFILE%\AppData\Local\Microsoft\WindowsApps\winget.exe" set "WINGET=%USERPROFILE%\AppData\Local\Microsoft\WindowsApps\winget.exe"
if not defined WINGET for /d %%D in ("%PF64%\WindowsApps\Microsoft.DesktopAppInstaller_*") do if exist "%%D\winget.exe" set "WINGET=%%D\winget.exe"
if defined WINGET (
  echo Winget: %WINGET%
) else (
  echo Winget not found - will use direct download installers when needed.
)

echo Checking Git...
set "GIT="
if exist "%PF64%\Git\cmd\git.exe" set "GIT=%PF64%\Git\cmd\git.exe"
if not defined GIT (
  where git >nul 2>&1
  if not errorlevel 1 (
    for /f "delims=" %%I in ('where git 2^>nul') do if not defined GIT set "GIT=%%I"
  )
)
if not defined GIT (
  echo git.exe not found under "%PF64%\Git\cmd". Installing Git...
  call :InstallGit
  if exist "%PF64%\Git\cmd\git.exe" set "GIT=%PF64%\Git\cmd\git.exe"
)
if not defined GIT (
  echo ERROR: git.exe still not found after install.
  pause
  exit /b 1
)
set "PATH=%PF64%\Git\cmd;%PATH%"
echo Using Git: %GIT%
echo Git OK.

REM Resolve 64-bit dotnet first. Never put "(x86)" on an IF line.
set "DOTNET="
set "DOTNET_X86=%SystemDrive%\Program Files (x86)\dotnet\dotnet.exe"
if exist "%PF64%\dotnet\dotnet.exe" set "DOTNET=%PF64%\dotnet\dotnet.exe"
if not defined DOTNET (
  if exist "%DOTNET_X86%" set "DOTNET=%DOTNET_X86%"
)
echo Checking .NET SDK 10...
if not defined DOTNET (
  echo dotnet.exe not found under "%PF64%\dotnet". Installing .NET SDK 10...
  call :InstallDotNetSdk10
  if exist "%PF64%\dotnet\dotnet.exe" set "DOTNET=%PF64%\dotnet\dotnet.exe"
)
if not defined DOTNET (
  if exist "%DOTNET_X86%" set "DOTNET=%DOTNET_X86%"
)
if not defined DOTNET (
  echo ERROR: dotnet.exe still not found after install.
  pause
  exit /b 1
)
set "PATH=%PF64%\dotnet;%PATH%"
set "SDK_LIST=%TEMP%\studentportal-dotnet-sdks.txt"
echo Using: %DOTNET%
call "%DOTNET%" --list-sdks > "%SDK_LIST%" 2>&1
echo Listed SDKs:
type "%SDK_LIST%"
findstr /B /C:"10." "%SDK_LIST%" >nul
if errorlevel 1 (
  echo .NET SDK 10 not listed. Installing...
  call :InstallDotNetSdk10
  call "%DOTNET%" --list-sdks > "%SDK_LIST%" 2>&1
  type "%SDK_LIST%"
  findstr /B /C:"10." "%SDK_LIST%" >nul
  if errorlevel 1 (
    echo ERROR: .NET SDK 10 still missing.
    pause
    exit /b 1
  )
)
echo .NET OK.

echo Checking Node.js...
set "NODE="
if exist "%PF64%\nodejs\node.exe" set "NODE=%PF64%\nodejs\node.exe"
if not defined NODE (
  where node >nul 2>&1
  if not errorlevel 1 (
    for /f "delims=" %%I in ('where node 2^>nul') do if not defined NODE set "NODE=%%I"
  )
)
if not defined NODE (
  echo node.exe not found under "%PF64%\nodejs". Installing Node.js LTS...
  call :InstallNodeLts
  if exist "%PF64%\nodejs\node.exe" set "NODE=%PF64%\nodejs\node.exe"
)
if not defined NODE (
  echo ERROR: node.exe still not found after install.
  pause
  exit /b 1
)
set "PATH=%PF64%\nodejs;%PATH%"
echo Using Node: %NODE%
call "%NODE%" -v
call "%PF64%\nodejs\npm.cmd" -v
if errorlevel 1 (
  echo ERROR: npm not working after Node install.
  pause
  exit /b 1
)
echo Node.js OK.

echo Git, .NET 10, and Node.js are ready.

REM =============================================================================
REM STEP 2 -- Firewall
REM =============================================================================
echo.
echo ========== STEP 2 / FIREWALL ==========
netsh advfirewall firewall show rule name="%FW_RULE_NAME%" >nul 2>&1
if errorlevel 1 (
  netsh advfirewall firewall add rule name="%FW_RULE_NAME%" dir=in action=allow protocol=TCP localport=%HTTP_PORT%
)
echo Firewall allows TCP %HTTP_PORT%.

REM =============================================================================
REM STEP 3 -- Stop old service and free port 5000
REM =============================================================================
echo.
echo ========== STEP 3 / STOP ==========
sc query "%APP_NAME%" >nul 2>&1
if not errorlevel 1 (
  sc stop "%APP_NAME%" >nul 2>&1
  ping -n 4 127.0.0.1 >nul
  sc delete "%APP_NAME%" >nul 2>&1
  ping -n 3 127.0.0.1 >nul
)
taskkill /F /IM "%EXE_NAME%" >nul 2>&1
ping -n 2 127.0.0.1 >nul

for /f "tokens=5" %%P in ('netstat -ano ^| findstr ":%HTTP_PORT% " ^| findstr LISTENING') do (
  echo Port %HTTP_PORT% is in use by PID %%P. Stopping that process.
  taskkill /F /PID %%P >nul 2>&1
)
ping -n 2 127.0.0.1 >nul

REM =============================================================================
REM STEP 4 -- Clone
REM =============================================================================
echo.
echo ========== STEP 4 / CLONE ==========
if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"
mkdir "%WORK_DIR%"
git clone --branch "%GIT_BRANCH%" --depth 1 "%REPO_URL%" "%WORK_DIR%"
if errorlevel 1 (
  echo ERROR: git clone failed.
  pause
  exit /b 1
)
copy /Y "%ENV_PREP%" "%WORK_DIR%\.env" >nul

REM =============================================================================
REM STEP 5 -- Build the website, then publish the API
REM =============================================================================
echo.
echo ========== STEP 5 / BUILD ==========
pushd "%WORK_DIR%\frontend"
call npm ci
if errorlevel 1 (
  popd
  echo ERROR: npm ci failed.
  pause
  exit /b 1
)
call npm run build
if errorlevel 1 (
  popd
  echo ERROR: frontend build failed.
  pause
  exit /b 1
)
popd

if exist "%APP_DIR%" rmdir /s /q "%APP_DIR%"
mkdir "%APP_DIR%"
"%DOTNET%" publish "%WORK_DIR%\%CSPROJ%" -c Release -r win-x64 --self-contained true -o "%APP_DIR%"
if errorlevel 1 (
  echo ERROR: dotnet publish failed.
  pause
  exit /b 1
)
if not exist "%APP_DIR%\%EXE_NAME%" (
  echo ERROR: %EXE_NAME% was not published.
  pause
  exit /b 1
)

if exist "%APP_DIR%\wwwroot" rmdir /s /q "%APP_DIR%\wwwroot"
mkdir "%APP_DIR%\wwwroot"
xcopy /E /I /Y "%WORK_DIR%\frontend\dist\*" "%APP_DIR%\wwwroot\" >nul
if not exist "%APP_DIR%\wwwroot\index.html" (
  echo ERROR: frontend dist was not copied to wwwroot.
  pause
  exit /b 1
)
copy /Y "%ENV_PREP%" "%APP_DIR%\.env" >nul

REM =============================================================================
REM STEP 6 -- Windows service
REM =============================================================================
echo.
echo ========== STEP 6 / SERVICE ==========
sc create "%APP_NAME%" binPath= "%APP_DIR%\%EXE_NAME%" start= auto DisplayName= "Music Tuition Portal"
if errorlevel 1 (
  echo ERROR: sc create failed.
  pause
  exit /b 1
)
sc description "%APP_NAME%" "Music Tuition Portal on port %HTTP_PORT%"
sc failure "%APP_NAME%" reset= 86400 actions= restart/5000/restart/5000/restart/5000
sc config "%APP_NAME%" start= auto

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0set-service-env.ps1" -EnvPath "%ENV_PREP%" -ServiceName "%APP_NAME%"
if errorlevel 1 (
  echo ERROR: could not set service environment.
  pause
  exit /b 1
)

sc start "%APP_NAME%"
if errorlevel 1 (
  echo ERROR: service did not start. Check the .env database path and password.
  pause
  exit /b 1
)

echo Waiting for http://127.0.0.1:%HTTP_PORT%/ ...
ping -n 8 127.0.0.1 >nul
powershell -NoProfile -Command "try { (Invoke-WebRequest -UseBasicParsing -Uri 'http://127.0.0.1:%HTTP_PORT%/' -TimeoutSec 20).StatusCode } catch { if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { exit 1 } }"
if errorlevel 1 (
  echo WARN: the service is installed but the page did not answer yet.
  echo Check: sc query %APP_NAME%
) else (
  echo Page answered on port %HTTP_PORT%.
)

echo.
echo ========== CLEANUP ==========
if exist "%WORK_DIR%" rmdir /s /q "%WORK_DIR%"

echo.
echo Done.
echo   Site:    http://localhost:%HTTP_PORT%/
echo   API:     http://localhost:%HTTP_PORT%/api
echo   Service: %APP_NAME%
echo   Files:   %APP_DIR%
echo.
echo Opening http://localhost:%HTTP_PORT%/
start "" "http://localhost:%HTTP_PORT%/"
pause
endlocal
exit /b 0

REM ---------------------------------------------------------------------------
REM Install .NET SDK 10: prefer winget, else official PowerShell installer into PF64\dotnet.
REM ---------------------------------------------------------------------------
:InstallDotNetSdk10
if defined WINGET (
  echo Using winget for Microsoft.DotNet.SDK.10 ...
  "%WINGET%" install --id Microsoft.DotNet.SDK.10 -e --source winget --accept-package-agreements --accept-source-agreements
  if not errorlevel 1 goto :eof
  echo Winget install failed or incomplete - trying PowerShell installer...
)
echo Downloading dotnet-install.ps1 for channel 10.0 into "%PF64%\dotnet" ...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ProgressPreference='SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; $s='%TEMP%\dotnet-install.ps1'; Invoke-WebRequest -UseBasicParsing -Uri 'https://dot.net/v1/dotnet-install.ps1' -OutFile $s; & $s -Channel 10.0 -InstallDir '%PF64%\dotnet'"
if errorlevel 1 (
  echo ERROR: PowerShell .NET install failed.
  exit /b 1
)
exit /b 0

REM ---------------------------------------------------------------------------
REM Install Git for Windows: prefer winget, else silent Git-64-bit.exe.
REM ---------------------------------------------------------------------------
:InstallGit
if defined WINGET (
  echo Using winget for Git.Git ...
  "%WINGET%" install --id Git.Git -e --source winget --accept-package-agreements --accept-source-agreements
  if exist "%PF64%\Git\cmd\git.exe" exit /b 0
  echo Winget Git install incomplete - trying direct download...
)
echo Downloading Git for Windows installer ...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ProgressPreference='SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; $rel=Invoke-RestMethod -Uri 'https://api.github.com/repos/git-for-windows/git/releases/latest'; $asset=$rel.assets | Where-Object { $_.name -match '^Git-.*-64-bit\.exe$' } | Select-Object -First 1; if (-not $asset) { throw 'Git 64-bit asset not found' }; $msi=Join-Path $env:TEMP $asset.name; Invoke-WebRequest -UseBasicParsing -Uri $asset.browser_download_url -OutFile $msi; $p=Start-Process -FilePath $msi -ArgumentList '/VERYSILENT','/NORESTART','/NOCANCEL','/SP-','/CLOSEAPPLICATIONS' -Wait -PassThru; if ($p.ExitCode -ne 0 -and $p.ExitCode -ne 3010) { throw ('Git installer exit ' + $p.ExitCode) }"
if errorlevel 1 (
  echo ERROR: Git direct install failed.
  exit /b 1
)
exit /b 0

REM ---------------------------------------------------------------------------
REM Install Node.js LTS: prefer winget, else silent official x64 MSI into Program Files.
REM ---------------------------------------------------------------------------
:InstallNodeLts
if defined WINGET (
  echo Using winget for OpenJS.NodeJS.LTS ...
  "%WINGET%" install --id OpenJS.NodeJS.LTS -e --source winget --accept-package-agreements --accept-source-agreements
  if exist "%PF64%\nodejs\node.exe" exit /b 0
  echo Winget Node install incomplete - trying MSI download...
)
echo Downloading Node.js LTS MSI ...
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ProgressPreference='SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; $idx=Invoke-RestMethod -Uri 'https://nodejs.org/dist/index.json'; $lts=$idx | Where-Object { $_.lts -ne $false } | Select-Object -First 1; if (-not $lts) { throw 'No Node LTS in index' }; $ver=$lts.version.TrimStart('v'); $url=('https://nodejs.org/dist/v{0}/node-v{0}-x64.msi' -f $ver); $msi=Join-Path $env:TEMP ('node-v{0}-x64.msi' -f $ver); $dest='%PF64%\nodejs'; Write-Host ('Downloading ' + $url); Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $msi; $arg=('/i \"{0}\" /qn /norestart INSTALLDIR=\"{1}\"' -f $msi, $dest); $p=Start-Process -FilePath 'msiexec.exe' -ArgumentList $arg -Wait -PassThru; if ($p.ExitCode -ne 0 -and $p.ExitCode -ne 3010) { throw ('Node MSI exit ' + $p.ExitCode) }"
if errorlevel 1 (
  echo ERROR: Node.js MSI install failed.
  exit /b 1
)
exit /b 0
