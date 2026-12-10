# ApprovalPO deploy (retired)

Do **not** deploy ApprovalPO. Approvals live in **eQuotation** at `/approval`.

| Action | Script |
|--------|--------|
| Deploy approvals | `..\eQuotation\deploy-eQuotation-gitlab.cmd` |
| Stop old ApprovalPO service | `..\retire-ApprovalPO.cmd` |
| Emergency rollback only | `..\_retired\ApprovalPO\` |

`deploy-ApprovalPO-gitlab.cmd` in this folder only prints this message and exits.
