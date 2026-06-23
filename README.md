# Oracle APEX + PL/SQL Delivery SDK

A reusable framework for building Oracle solutions with an **APEX 26.1 frontend** and a
**backend-first PL/SQL** core, targeting **1,000+ concurrent sessions**. It captures the house
build method (requirements → analysis → HLD → LLD → build → test), naming conventions, coding
standards, performance rules, and the APEX UX/style guide — so every project starts consistent.

Schema: `APPS` · Environments: `LM_DEV_DBCS` (dev), `LM_PROD_DBCS` (prod) — see
`docs/CONNECTION-RUNBOOK.md`.

## Contents

| Doc | Purpose | Status |
|-----|---------|--------|
| `docs/01-naming-conventions.md`     | `XX<MODULE>_*` object & APEX naming standard | ✅ v1.0 |
| `docs/02-plsql-backend-standards.md`| Backend-first packages, status/txn/error/log patterns | ✅ v1.0 |
| `docs/05-apex-ux-style-guide.md`    | APEX UX/style standard — the look common to all apps | ✅ v2.0 |
| `assets/apex/sdk-theme.css`         | On-brand light helpers (UT vars, ocean accent, flat KPI tiles) | ✅ |
| `assets/apex/kpi-card-snippet.html` | Standard summary-tile markup | ✅ |
| `assets/apex/sdk-dashboard.css`     | Deprecated (f111 p7–8 dark/gradient one-off — not the standard) | ⛔ |
| `docs/03-performance-1k-sessions.md`| Concurrency & performance playbook | ⏳ next |
| `docs/04-methodology-hld-lld.md`    | SDLC method + HLD/LLD fill-in templates | ⏳ next |
| `docs/CONNECTION-RUNBOOK.md`        | DB connection + SQLcl MCP setup (verified) | ✅ |
| `mcp/`                              | SQLcl MCP server config & helper scripts | ✅ |
| `samples/`                          | House reference code the standards are derived from | (local only) |

APEX baseline (the look common to every production app): Universal Theme **42**, **Redwood
Light**, **ocean** pillar, APEX **24.2**; text logo = app name, left nav, IR-driven, Drawer
dialogs, large buttons. (f111 pages 7–8 dark/gradient dashboard is an excluded exception.)

## How to use

1. New project → assign a module code in `docs/01-naming-conventions.md` (e.g. `XXLM`).
2. Draft requirements → HLD → LLD with the templates in `docs/04`.
3. Build the backend packages per `docs/02`, the schema per `docs/01`, applying `docs/03`.
4. Build the APEX app per `docs/05`, calling packages only — no logic in pages.
5. Develop/test on `LM_DEV_DBCS`; promote to `LM_PROD_DBCS` via change request.

## Conventions at a glance

- Objects: `XX<MODULE>_<NAME>[_TOKEN]` under `APPS` (`XXLM_LEASE_HEADER`, `_SEQ`, `_PK`, `_TRG`).
- WHO columns on every table; `Y/N` `*_FLAG`s.
- Business logic in `XX<MOD>_<NAME>_PKG`; APEX just calls it.
- Status contract: `P_STATUS_CODE` (`S`/`E`/`W`) + `P_MESSAGE`; transactions owned by the caller.

## Security / repo hygiene

`Credentials*.env`, the `mcp/wallet/` folder, and all secrets are **gitignored**. Never commit
credentials or the contents of `samples/` if it contains production data. See `.gitignore`.
