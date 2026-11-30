# SqlAccountSync SDK Live deploy (GitLab)

Double-click:

- `deploy-SqlAccountSync-SDK-gitlab.cmd`
- Click **Yes** on UAC

What it does:

1. Opens Notepad for `.env` (`TENANT_CODE`, AWS keys, bootstrap URL)
2. Checks `SQLAcc.BizApp` COM registration
3. Offers `aws login` if AWS CLI session expired
4. Clones the latest **`sdk-conversion`** from GitLab, prints the commit being deployed, and publishes self-contained win-x64 to a staging folder. If this fails, the running app is left as it is
5. Stops the running app and disables the old **SqlAccountSync** Windows service (API mode)
6. Swaps the new build into `C:\Apps\SqlAccountSync\publish`
7. Creates scheduled task **SqlAccountSync-SDK** — At log on, highest privileges, restart on failure
8. Starts the task and opens `http://127.0.0.1:5030/`

Prerequisite checklist: see `SqlAccountSync\docs\SDK_SETUP.md` in the multiDBSync repo.

Requires **.NET 10 SDK** on the build host (MDB-T03). The script installs `Microsoft.DotNet.SDK.10` and `Microsoft.DotNet.AspNetCore.10` via winget when missing. Publish is self-contained win-x64.

## After reboot / AutoLogon (MDB-T02)

SDK Live starts only after the SDK Windows user has an interactive session. For automatic recovery after reboot:

1. Follow **`docs/AUTOLOGON_AND_REBOOT_RUNBOOK.md`** (Sysinternals Autologon — never put passwords in this folder or git).
2. Verify scheduled task **SqlAccountSync-SDK** (At log on) and `GET /health` → `{"status":"ok"}`.
3. Configure external monitoring on a **separate** host: `tools/MultiDbHealthMonitor` (see `docs/MDB-T02_HEALTH_MONITORING.md`).
4. Track tenants in `docs/MDB-T02_TENANT_ROLLOUT.csv`. Do **not** reboot production without explicit approval.
