# eQuotation deploy (GitLab)

Double-click:

- `deploy-eQuotation-gitlab.cmd`
- Click **Yes** on UAC

Uses `validate-env.ps1` in this folder for the Notepad `.env` gate. Service name: **ProAcc_eQuotation** (port **8880**).

**Includes Approval** at `/approval` (Purchase / Sales / Goods Receiving / Delivery Orders). Company databases are under **Settings** (`/admin/pricing-priority-rules`). If an old `ApprovalPO` Windows service is still running, stop it with `..\retire-ApprovalPO.cmd`.

## One SQL Account SDK owner per PC (MDB-T06 / XR-T01)

eQuotation can run quotation writes in **SDK mode** (COM / `SQLAcc.BizApp`). MultiDBSync (SqlAccountSync SDK Live) also owns the SQL Account SDK on its host.

**Interim rule (until shared bridge XR-T01):**

- Prefer: do **not** run eQuotation with write provider = **Sdk** on the same PC as **MultiDBSync / SqlAccountSync-SDK**.
- Prefer: on a MultiDBSync SDK host, keep eQuotation on **REST**.
- Prefer: on an eQuotation SDK host, do not deploy MultiDBSync SDK Live.

Two SDK owners on one PC can spawn multiple `SQLACC.exe` clients and unstable COM sessions.

**Remediation deferred (2026-11-30):** leave dual SDK as-is until XR-T01 or an explicit owner choice. See multiDBSync `docs/MDB-T06_ONE_SDK_OWNER_PER_PC.md`.

See also: `DeployCommands/SqlAccountSync-SDK/README.md`.
