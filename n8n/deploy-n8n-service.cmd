@echo off
setlocal EnableExtensions
title n8n NSSM service

REM =============================================================================
REM Install n8n as a Windows service so the published workflows keep running
REM after logoff and reboot.
REM
REM The service runs n8n. It does not run a workflow JSON file by itself.
REM Data, the published "Every 5 Minutes Email Test" workflow, and the SMTP
REM credential stay in N8N_USER_FOLDER.
REM
REM Double-click is OK. The script asks for Administrator once.
REM =============================================================================

set "APP_NAME=n8n"
set "NODE_EXE=C:\Program Files\nodejs\node.exe"
set "N8N_BIN=C:\Users\sqlsupport\AppData\Roaming\npm\node_modules\n8n\bin\n8n"
set "N8N_DIR=C:\Users\sqlsupport\AppData\Roaming\npm\node_modules\n8n"
set "N8N_DATA=C:\Users\sqlsupport\.n8n"
set "N8N_PORT=5678"

net session >nul 2>&1
if errorlevel 1 (
  echo Requesting Administrator...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b 0
)

if not exist "%NODE_EXE%" (
  echo ERROR: Node.js not found at "%NODE_EXE%"
  goto :fail
)
if not exist "%N8N_BIN%" (
  echo ERROR: n8n not found at "%N8N_BIN%"
  echo Install with: npm install -g n8n
  goto :fail
)
if not exist "%N8N_DATA%" mkdir "%N8N_DATA%"

where nssm >nul 2>&1
if errorlevel 1 (
  echo ERROR: nssm not in PATH.
  goto :fail
)

echo Stopping anything already listening on %N8N_PORT%...
for /f "tokens=5" %%P in ('netstat -ano ^| findstr ":%N8N_PORT%" ^| findstr LISTENING') do (
  echo   Ending PID %%P
  taskkill /F /PID %%P >nul 2>&1
)
timeout /t 2 /nobreak >nul

echo Removing old service if present...
nssm stop "%APP_NAME%" >nul 2>&1
nssm remove "%APP_NAME%" confirm >nul 2>&1
sc stop "%APP_NAME%" >nul 2>&1
sc delete "%APP_NAME%" >nul 2>&1
timeout /t 2 /nobreak >nul

echo Installing %APP_NAME%...
nssm install "%APP_NAME%" "%NODE_EXE%" "%N8N_BIN%" start
if errorlevel 1 goto :fail
nssm set "%APP_NAME%" AppDirectory "%N8N_DIR%"
nssm set "%APP_NAME%" AppStdout "%N8N_DATA%\service-output.log"
nssm set "%APP_NAME%" AppStderr "%N8N_DATA%\service-error.log"
nssm set "%APP_NAME%" AppRotateFiles 1
nssm set "%APP_NAME%" AppRotateBytes 1048576
nssm set "%APP_NAME%" AppEnvironmentExtra "N8N_USER_FOLDER=%N8N_DATA%" "N8N_HOST=localhost" "N8N_PORT=%N8N_PORT%" "N8N_PROTOCOL=http" "GENERIC_TIMEZONE=Asia/Singapore"
nssm set "%APP_NAME%" AppExit Default Restart
nssm set "%APP_NAME%" AppRestartDelay 5000
nssm set "%APP_NAME%" Start SERVICE_AUTO_START
nssm set "%APP_NAME%" DisplayName "n8n"
nssm set "%APP_NAME%" Description "n8n workflow runner. Published workflows in %N8N_DATA%."
nssm set "%APP_NAME%" ObjectName LocalSystem

echo Starting %APP_NAME%...
nssm start "%APP_NAME%"
timeout /t 8 /nobreak >nul

echo.
nssm status "%APP_NAME%"
netstat -ano | findstr ":%N8N_PORT%" | findstr LISTENING
echo.
echo Editor: http://localhost:%N8N_PORT%/
echo Logs:   %N8N_DATA%\service-output.log
echo The published workflow runs from the database in %N8N_DATA%.
echo.
pause
endlocal
exit /b 0

:fail
echo.
echo Deploy FAILED.
pause
endlocal
exit /b 1
