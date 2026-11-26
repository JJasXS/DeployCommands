# SqlAccountSync SDK Live deploy (GitLab)

Double-click:

- `deploy-SqlAccountSync-SDK-gitlab.cmd`
- Click **Yes** on UAC

What it does:

1. Opens Notepad for `.env` (`TENANT_CODE`, AWS keys, bootstrap URL, optional `SDK_SECRET_ID`)
2. Checks `SQLAcc.BizApp` COM registration
3. Offers `aws login` if AWS CLI session expired
4. Clones the latest **`sdk-conversion`** from GitLab, prints the commit being deployed, and publishes self-contained win-x64 to a staging folder. If this fails, the running app is left as it is
5. Stops the running app and disables the old **SqlAccountSync** Windows service (API mode)
6. Swaps the new build into `C:\Apps\SqlAccountSync\publish`
7. Creates scheduled task **SqlAccountSync-SDK** — At log on, highest privileges, restart on failure
8. Starts the task and opens `http://127.0.0.1:5030/`

Prerequisite checklist: see `SqlAccountSync\docs\SDK_SETUP.md` in the multiDBSync repo.
