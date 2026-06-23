# DB Connection Runbook — LM_DEV_DBCS

Verified working **2026-06-20**.

## Facts learned
- Target: `207.127.98.133:1521/LSDEV_PDB1.PUBLIC.VCNEVKZDEV1.ORACLEVCN.COM`
- DB: `LSDEV_PDB1` · Schema: `APPS` · **APEX 26.1.0**
- The server **enforces Native Network Encryption (NNE)** on the wire.
- Consequence: a **thin** driver alone cannot connect.
  - python-oracledb thin → `DPY-3001` (NNE not supported in thin).
  - Must use **thick mode** with a local Oracle client.
- Local Oracle client used for thick mode: `C:\Oracle_Client_21_9`.

## Working method A — Python (verified)
```bat
"C:\Users\Mahmoud Rashad\AppData\Local\Python\pythoncore-3.14-64\python.exe" ^
  "C:\AI\Claude Code\oracle-apex-sdk\mcp\scripts\connect_test.py"
```
Script auto-detects NNE and switches to thick mode via `C:\Oracle_Client_21_9`.
Output: `OK  db=LSDEV_PDB1  pdb=LSDEV_PDB1  user=APPS ...`

## Working method B — SQLcl (for the MCP server) — IN PROGRESS
SQLcl was defaulting to the OCI/thick driver but failing on `no ocijdbc23`
(client is 21.x, SQLcl 26.1 wants a 23 OCI lib). Fix: force the **JDBC thin**
driver, which DOES support NNE. Connect with an explicit thin URL:
```
connect -save LM_DEV_DBCS -savepwd APPS@jdbc:oracle:thin:@//207.127.98.133:1521/LSDEV_PDB1.PUBLIC.VCNEVKZDEV1.ORACLEVCN.COM
```

## Environments / saved connections
| Saved name     | Env file              | Host:Port/Service                                                  | Notes |
|----------------|-----------------------|-------------------------------------------------------------------|-------|
| LM_DEV_DBCS    | Credentials.env       | 207.127.98.133:1521/LSDEV_PDB1.PUBLIC.VCNEVKZDEV1.ORACLEVCN.COM    | Dev — verified |
| LM_PROD_DBCS   | Credentials_PROD.env  | 193.122.92.43:1521/LSPROD_PDB1.LOADBALANCER.VCNPRODPUB.ORACLEVCN.COM | **PRODUCTION** |

One `oracle-sqlcl` MCP server exposes both; pick the connection by name.

### Add the PROD connection (run on your machine)
```
"C:\AI\Claude Code\oracle-apex-sdk\mcp\scripts\run-sqlcl.bat" /nolog
connect -save LM_PROD_DBCS -savepwd APPS@jdbc:oracle:thin:@//193.122.92.43:1521/LSPROD_PDB1.LOADBALANCER.VCNPRODPUB.ORACLEVCN.COM
-- enter PROD password, then:
@"C:\AI\Claude Code\oracle-apex-sdk\mcp\scripts\smoke-test.sql"
exit
```
Python check for PROD:
```
"C:\Users\Mahmoud Rashad\AppData\Local\Python\pythoncore-3.14-64\python.exe" ^
  "C:\AI\Claude Code\oracle-apex-sdk\mcp\scripts\connect_test.py" Credentials_PROD.env
```

### PROD safety
- Read-only by default. No DDL/DML on PROD without an approved change request.
- Build and test everything on DEV first; promote deliberately.

## Notes
- `Credentials*.env` hold DB_USER / DB_PASSWORD (gitignored).
- No wallet involved (DBCS, not Autonomous mTLS).
