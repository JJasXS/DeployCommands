# ApprovalPO deploy (retired)

Do **not** deploy ApprovalPO. Approvals live in **eQuotation** at `/approval`.

| Action | Script |
|--------|--------|
| Deploy approvals | `..\..\eQuotation\deploy-eQuotation-gitlab.cmd` |
| Stop old ApprovalPO service | `..\..\retire-ApprovalPO.cmd` |
| Emergency rollback only | scripts in this folder (`deploy-ApprovalPO-gitlab.cmd` + `validate-env.ps1`) |

After a normal eQuotation deploy from `main`, do not run `deploy-ApprovalPO-*.cmd` unless you intentionally roll back.
