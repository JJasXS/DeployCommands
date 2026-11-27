@echo off
setlocal EnableExtensions
title ProAcc eScan Rollback

REM Puts back the build kept by the last deploy (C:\Apps\ProAccScanner-previous),
REM including its own .env. Documents already saved in SQL Account are not touched.

set "APP_NAME=ProAccScanner"
set "EXE_NAME=FirebirdWeb.exe"
set "APP_DIR=C:\Apps\ProAccScanner"
set "PREV_DIR=C:\Apps\ProAccScanner-previous"
set "FAILED_DIR=C:\Apps\ProAccScanner-failed"

net session >nul 2>&1
if errorlevel 1 (
  powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

if not exist "%PREV_DIR%\%EXE_NAME%" (
  echo ERROR: no previous build in %PREV_DIR%.
  pause
  exit /b 1
)

echo Stopping service...
sc stop "%APP_NAME%" >nul 2>&1
timeout /t 5 /nobreak >nul
taskkill /F /IM "%EXE_NAME%" >nul 2>&1
timeout /t 2 /nobreak >nul

if exist "%FAILED_DIR%" rmdir /s /q "%FAILED_DIR%"
if exist "%APP_DIR%" ren "%APP_DIR%" "ProAccScanner-failed"
if exist "%APP_DIR%" (
  echo ERROR: could not move the current app folder, it is still in use.
  pause
  exit /b 1
)
ren "%PREV_DIR%" "ProAccScanner"

sc start "%APP_NAME%"
timeout /t 6 /nobreak >nul
sc query "%APP_NAME%"
echo Rolled back. Press any key to close.
pause
exit /b 0
