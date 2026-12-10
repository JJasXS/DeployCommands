@echo off
setlocal EnableExtensions
title ApprovalPO retired — use eQuotation

echo.
echo ApprovalPO deploy is retired.
echo Approvals now live in eQuotation: http://localhost:8880/approval
echo.
echo Deploy:   DeployCommands\eQuotation\deploy-eQuotation-gitlab.cmd
echo Stop old: DeployCommands\retire-ApprovalPO.cmd
echo Rollback scripts only: DeployCommands\_retired\ApprovalPO\
echo.
pause
exit /b 1
