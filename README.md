# DeployCommands

Double-click Windows deploy scripts for ProAcc projects. Clones from **GitLab only**.

| File | Source |
|------|--------|
| `deploy-*-gitlab.cmd` | Clones from `https://gitlabsvr.oneclickclouds.com/softwaredevelopment/<repo>.git` |
| `validate-env.ps1` | Must sit next to the `.cmd` (Notepad `.env` gate) |

For GitHub deploys use the separate **DeployCommands-Github** repo (`https://github.com/JJasXS/DeployCommands-Github`).

**AWS tenant setup (DynamoDB + Secrets Manager):** see [`docs/AWS-Tenant-Config-Guide.pdf`](docs/AWS-Tenant-Config-Guide.pdf) (source: [`docs/AWS-Tenant-Config-Guide.md`](docs/AWS-Tenant-Config-Guide.md)).

## How to run

1. Double-click the `.cmd` (do **not** paste into PowerShell).
2. Click **Yes** on the UAC prompt.
3. Notepad opens first — fill `.env`, **Save**, then **Close**.
4. Deploy continues (clone → publish/install → Windows service).

GitLab scripts use **HTTPS** (port 443). SSH `git@...` (port 22) is often blocked behind Cloudflare.

## Client deploy notes

- Keep `validate-env.ps1` in the **same folder** as the `.cmd` you run.
- The PC needs network access and git HTTPS auth for GitLab. Use a cached credential, PAT, or signed-in Git Credential Manager.
- .NET apps auto-install Git + the required SDK via winget when missing, and publish **self-contained** win-x64.
- **eQuotation** auto-installs Git, Python 3.11, and NSSM via winget when missing (if winget fails for NSSM, install it manually and ensure `nssm` is on PATH).
- **ABS_System** deploys branch `main`.
- **SqlAccountSync-SDK** (preferred): clones `multiDBSync` `master`, scheduled task on port 5030 — see `SqlAccountSync-SDK\README.md`. API/service deploy scripts are under `_retired\SqlAccountSync\`.
- **MDB-T06:** prefer one SDK owner per PC (see `SqlAccountSync-SDK\README.md` and `eQuotation\README.md`). Remediation deferred 2026-11-30 until XR-T01 or an explicit owner choice.
- **StudentPortal** listens on **5000** (API and the built site together). Vite dev port **5173** is only for `run.ps1`. Needs the .NET 10 SDK and Node.js. Optional tenant mode: set `TENANT_CODE` (for example `TNT10003`), `TENANT_BOOTSTRAP_API_URL` and the AWS keys, and the API reads its database and SDK login from `TENANT_CONFIG` and Secrets Manager at startup.

## Projects

| Folder | Service | Port | Branch | Notes |
|--------|---------|------|--------|-------|
| `ProAccScanner` | `ProAccScanner` | 8443 | `main` | eScan / `FirebirdWeb.exe` |
| `ABS_System` | `ABS_System` | 8080 | `main` | e-Booking |
| `eQuotation` | `ProAcc_eQuotation` | 8880 | `main` | Python + NSSM; **includes Approval** at `/approval` |
| ~~`ApprovalPO`~~ | retired | — | — | Moved into eQuotation. Rollback scripts under `_retired\ApprovalPO\`. Old-service removal script: `_retired\ApprovalPO\retire-ApprovalPO.cmd` (service already gone). |
| ~~`autoEmailing`~~ | retired | — | — | Replaced by eQuotation > Auto Emailing (Outstanding Sales Order). Scripts under `_retired\autoEmailing\`. Service `SQL Accounting Email Worker` stopped and disabled (remove with `sc delete` if no longer needed). |
| `SqlAccountSync-SDK` | scheduled task `SqlAccountSync-SDK` | 5030 | `master` | SDK live (preferred). Repo `multiDBSync` |
| ~~`SqlAccountSync`~~ | retired | 5030 | `master` | Old Windows **service** / API mode. Rollback under `_retired\SqlAccountSync\` |
| `ProAccLanding` | `ProAccLanding` | 8090 | `main` | Landing site; Python stdlib + NSSM; binds 127.0.0.1 only (HTTPS proxy in front); likes DB in `C:\Apps\ProAccLanding-data` |
| `StudentPortal` | `StudentPortal` | 5000 | `main` | Music Tuition Portal; `MusicTuitionPortal.Api.exe`; .NET 10. Dev UI port 5173 is not the service |

## Required `.env` keys

All tenant-bootstrap apps need:

- `TENANT_CODE`
- `TENANT_BOOTSTRAP_API_URL` (tenant-config API invoke URL; no longer defaulted in `appsettings.json`)

Most apps also need:

- `AWS_REGION`
- `AWS_ACCESS_KEY_ID`
- `AWS_SECRET_ACCESS_KEY`

`TenantBootstrap__AwsApiBaseUrl` is accepted instead of `TENANT_BOOTSTRAP_API_URL` if you prefer the .NET env naming.

StudentPortal uses its own keys: `ASPNETCORE_URLS` (`http://0.0.0.0:5000`), `VITE_API_URL` (`/api` same-origin — required for Cloudflare/public hosts), `DatabaseProvider`, `SqlAccount__DatabasePath`, `SqlAccount__DbUser`, and `SqlAccount__DbPassword` (these three are optional when `TENANT_CODE` is set). No `Jwt__` keys are needed. Optional live defaults in the deploy template: `SqlAccount__SdkDatabase=PORTAL.FDB`, `Branding__LogoPath`, `Auth__ShowLoginPicker=true`, and `APP_MODE=dev` (on-screen OTP when SMTP is unset).
