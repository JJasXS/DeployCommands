# ProAcc AWS Tenant Config Guide

**Region:** `ap-southeast-1`

For each customer you only need to get these right:

1. **Tenant code**
2. **Database path**
3. **Secrets Manager** — only if the app uses SQL Account **SDK**

Everything else is shared / already set up.

**Ignore `license` / subscription fields** — not used. Leave them alone if they already exist in DynamoDB.

---

## 1. Tenant code

- Pick a code, e.g. `TNT10007` or a short name like `JUSPRINTSCAN`
- Store it in DynamoDB table **`TENANT_CONFIG`** as the partition key `tenantCode`
- Put the same value in the deploy Notepad `.env` as `TENANT_CODE=...`

The app loads config with:

`.../proacc-tenant-config-api?tenantCode=YOUR_TENANT_CODE`

---

## 2. Database path

In the DynamoDB item, set the Firebird login DB path:

```json
"database": {
  "dbHost": "localhost",
  "dbPort": 3050,
  "dbPath": "C:\\eStream\\SQLAccounting\\DB\\LOGIN.FDB",
  "dbCharset": "UTF8",
  "dbDialect": 3
}
```

**Important:** `dbPath` must be the real path on that customer's PC.

Also set:

- `tenantName` — display name
- `status` — `ACTIVE`

Do **not** set or update `license` / `license.expiryDate` — not used.

---

## 3. Secrets Manager (only if using SDK)

Skip this if the app does **not** use SQL Account SDK.

If it does (SqlAccountSync SDK / apps that need COM login per company), create:

**Secret name:** `proacc/tenant/{TENANT_CODE}/sdkConnections`

```json
{
  "companies": [
    {
      "name": "UAMAT",
      "dcfPath": "C:\\eStream\\SQLAccounting\\Share\\SQLACC.DCF",
      "database": "ACC-UAMAT.FDB",
      "username": "ADMIN",
      "password": "YOUR_SQL_ACCOUNT_PASSWORD"
    }
  ]
}
```

Then point DynamoDB at it:

```json
"sdk": {
  "sdkConnectionsSecretRef": "proacc/tenant/YOUR_TENANT_CODE/sdkConnections"
}
```

- `name` = company code in the app
- `database` = filename only
- `dcfPath` / `password` = real values on that PC

---

## Deploy Notepad (on the PC)

```
TENANT_CODE=YOUR_TENANT_CODE
TENANT_BOOTSTRAP_API_URL=https://v2wwsho311.execute-api.ap-southeast-1.amazonaws.com/default/proacc-tenant-config-api
AWS_REGION=ap-southeast-1
AWS_ACCESS_KEY_ID=...
AWS_SECRET_ACCESS_KEY=...
```

---

## Checklist

1. Create / update DynamoDB row: **tenant code** + **dbPath**
2. If SDK: create **sdkConnections** secret and set `sdkConnectionsSecretRef`
3. Deploy; fill Notepad with the same **TENANT_CODE**
4. Restart service after AWS changes
5. Ignore **license** fields — not used
