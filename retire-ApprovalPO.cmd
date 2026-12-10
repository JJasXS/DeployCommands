@echo off
setlocal EnableExtensions
title Retire ApprovalPO (use eQuotation /approval)

REM Stops and removes the ApprovalPO Windows service and firewall rules.
REM Approvals now live in eQuotation at /approval — do not redeploy ApprovalPO.

net session >nul 2>&1
if errorlevel 1 (
  echo Requesting Administrator...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b 0
)

set "APP_NAME=ApprovalPO"
set "FW_HTTP=ApprovalPO 2095"
set "FW_HTTPS=ApprovalPO 2096"

echo.
echo ===== Retire ApprovalPO =====
echo Service: %APP_NAME%
echo.

sc query "%APP_NAME%" >nul 2>&1
if not errorlevel 1 (
  echo Stopping %APP_NAME%...
  sc stop "%APP_NAME%" >nul
  timeout /t 3 /nobreak >nul
  echo Deleting service %APP_NAME%...
  sc delete "%APP_NAME%"
) else (
  echo Service %APP_NAME% not found ^(already removed^).
)

echo Removing firewall rules...
netsh advfirewall firewall delete rule name="%FW_HTTP%" >nul 2>&1
netsh advfirewall firewall delete rule name="%FW_HTTPS%" >nul 2>&1

echo.
echo Done. Use eQuotation Approval: http://localhost:8880/approval
echo Rollback scripts ^(if needed^): DeployCommands\_retired\ApprovalPO\
echo.
if /I "%APPROVALPO_RETIRE_NOPAUSE%"=="1" goto :eof
pause
