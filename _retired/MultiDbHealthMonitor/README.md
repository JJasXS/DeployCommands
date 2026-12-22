# MultiDbHealthMonitor deploy pointer

Source of truth lives in the MultiDBSync repo:

`SqlAccountSync/tools/MultiDbHealthMonitor/`

Docs:

- `SqlAccountSync/docs/MDB-T02_HEALTH_MONITORING.md`
- `SqlAccountSync/docs/AUTOLOGON_AND_REBOOT_RUNBOOK.md`

Publish and run on a **central ops host** (not the tenant MultiDBSync server). Never commit SMTP passwords or Autologon credentials here.