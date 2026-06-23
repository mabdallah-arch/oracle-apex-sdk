# SQLcl MCP Server — Setup (Direct TCP / DBCS)

> STATUS: connection VERIFIED 2026-06-20. Saved SQLcl connection `LM_DEV_DBCS`
> (thin, NNE-capable) connects to LSDEV_PDB1 as APPS. APEX 26.1.0.
> The DB enforces Native Network Encryption — the saved connection uses the
> **thin** JDBC driver on purpose (it supports NNE; the OCI/thick route fails
> because the local client is 21.x but SQLcl 26.1 wants a 23 OCI lib).


We use **Oracle's native SQLcl MCP Server** (shipped with SQLcl 25.2+, July 2025).
No custom server to build — SQLcl exposes an MCP endpoint over STDIO via `sql -mcp`.
This DB is a **DBCS** reached by direct TCP (host:port/service), so **no wallet is needed**.

Connection (from your TNS entry `LM_DEV_DBCS`):
`207.127.98.133:1521/LSDEV_PDB1.PUBLIC.VCNEVKZDEV1.ORACLEVCN.COM`

> Runs on **your machine** — the host is on your network/VCN and is not reachable
> from Claude's sandbox. You run the steps below; paste me the (non-secret) results.

## Prerequisites
1. **JDK 17+** (SQLcl 25.x requires it).
2. **SQLcl 25.2+** — https://www.oracle.com/database/sqldeveloper/technologies/sqlcl/
   (unzip, add its `bin` to PATH so `sql` works in a terminal)
3. Filled-in `..\.env` (copied from `.env.example`).

## Step 1 — One-time: create a saved SQLcl connection
SQLcl stores the password encrypted in its own secret store (not in `.env`).
```bat
sql /nolog
SQL> connect -save xxlm_dev -savepwd YOUR_USER@207.127.98.133:1521/LSDEV_PDB1.PUBLIC.VCNEVKZDEV1.ORACLEVCN.COM
-- enter password when prompted
SQL> exit
```

## Step 2 — Smoke test the connection
```bat
sql -S xxlm_dev @scripts\smoke-test.sql
```
Expected: one row showing STATUS=OK, the DB name, your user, and the time.

## Step 3 — Register the MCP server with your AI client
Launch SQLcl in MCP mode. Generic MCP config:
```json
{
  "mcpServers": {
    "oracle-sqlcl": {
      "command": "C:\\path\\to\\sqlcl\\bin\\sql.exe",
      "args": ["-mcp"]
    }
  }
}
```
- In **VS Code** with the *SQL Developer for VS Code* extension, the MCP server is
  registered automatically — you just pick the saved connection `xxlm_dev`.
- For the **Claude desktop / Cowork** connector list, add the same command/args via
  the app's MCP/connector settings (use the full path to `sql.exe`).
- Once connected, the agent gets SQLcl MCP tools: list connections, connect, run
  SQL/PLSQL, read schema metadata — all through SQLcl's audited security model.

## Security notes
- Saved-connection password lives in SQLcl's encrypted store, **not** in `.env`.
- `.env` holds only what scripted checks need; it is gitignored.
- Use a least-privilege schema/user for day-to-day MCP work.
