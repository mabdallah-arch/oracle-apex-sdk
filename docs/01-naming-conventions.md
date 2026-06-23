# Naming Conventions Standard

Status: v1.0 — derived from house samples (`XXIP_*`, `XXLA_*`) and applied going forward.
Scope: all custom database objects and APEX artifacts. Schema: `APPS`.

## 1. The core rule

```
XX <MODULE> _ <OBJECT_NAME> [_ <TYPE_TOKEN>] [_ <NN>]
```

- `XX` — fixed prefix marking a custom (non-seeded) object.
- `<MODULE>` — 2–4 letter module/solution code immediately after `XX`, no separator.
- `_` — underscore separates every part after the module code.
- `<OBJECT_NAME>` — business entity, singular where natural (e.g. `LEASE_HEADER`).
- `<TYPE_TOKEN>` — object-type suffix (table has none; see catalog below).
- `<NN>` — sequence number when several of a kind exist (`_N1`, `_UK2`).

Max identifier length is 128 chars (DB 12.2+); keep names well under that and favor readable abbreviations.

## 2. Module codes

| Code   | Module / Solution            |
|--------|------------------------------|
| `XXLM` | Lease Management             |
| `XXIP` | Integration Platform         |
| `XXLA` | Lease Accounting             |
| `XXVM` | Vendor Management            |
| `XXIS` | Inventory Serials            |
| `XXTS` | Technical Support System     |
| `XXFDH`| Financial Data Hub           |

Register every new module code here before first use so prefixes stay unique.

## 3. Object-type catalog (suffix tokens)

Tokens are **suffixes**, matching the house samples (`XXIP_INTEGRATION_SOURCES_PK`, `_SEQ`, `_TRG`).

| Object                     | Token        | Example                                   |
|----------------------------|--------------|-------------------------------------------|
| Table                      | *(none)*     | `XXLM_LEASE_HEADER`                        |
| Global temporary table     | `_GTT`       | `XXLM_LEASE_CALC_GTT`                      |
| View                       | `_V`         | `XXLM_LEASE_SUMMARY_V`                     |
| Materialized view          | `_MV`        | `XXLM_LEASE_BALANCE_MV`                    |
| Materialized view log      | `_MVL`       | `XXLM_LEASE_HEADER_MVL`                    |
| Sequence                   | `_SEQ`       | `XXLM_LEASE_HEADER_SEQ`                    |
| Primary key constraint     | `_PK`        | `XXLM_LEASE_HEADER_PK`                     |
| Unique key constraint      | `_UK<n>`     | `XXLM_LEASE_HEADER_UK1`                    |
| Foreign key constraint     | `_FK<n>`     | `XXLM_LEASE_LINE_FK1`                      |
| Check constraint           | `_CK<n>`     | `XXLM_LEASE_HEADER_CK1`                    |
| Index (non-unique)         | `_N<n>`      | `XXLM_LEASE_LINE_N1`                       |
| Index (unique, non-PK)     | `_U<n>`      | `XXLM_LEASE_HEADER_U1`                     |
| Trigger                    | `_TRG`       | `XXLM_LEASE_HEADER_TRG`                    |
| Package                    | `_PKG`       | `XXLM_LEASE_PKG`                           |
| Standalone procedure       | `_PRC`       | `XXLM_LEASE_REBUILD_PRC` (prefer packages) |
| Standalone function        | `_FNC`       | `XXLM_NEXT_DUE_DATE_FNC` (prefer packages) |
| Object / collection type   | `_TYP`       | `XXLM_LEASE_LINE_TYP`                      |
| Synonym                    | `_SYN`       | `XXLM_LEASE_HEADER_SYN`                    |
| Database link              | `_DBL`       | `XXIP_FUSION_DBL`                          |
| Directory                  | `_DIR`       | `XXIP_INBOUND_DIR`                         |
| Application context        | `_CTX`       | `XXLM_SECURITY_CTX`                        |
| Scheduler job / program    | `_JOB`       | `XXIP_FLOW_RUNNER_JOB`                     |
| Error / log table          | `_LOG`       | `XXLM_ERROR_LOG` / `XXLM_AUDIT_LOG`        |

Notes:
- The `_PK` index and `_PK` constraint intentionally share the name (the index backs the constraint), exactly as in the samples.
- One sample view (`XXIP_RUNNABLE_FLOW_STEPS`) ships without `_V`. Going forward, **always use `_V`**; leave legacy names as-is unless refactored.

## 4. Column conventions

| Aspect            | Rule                                                                 |
|-------------------|----------------------------------------------------------------------|
| Surrogate key     | `<ENTITY>_ID NUMBER`, populated from `_SEQ` (see backend standard).   |
| Boolean           | `<THING>_FLAG VARCHAR2(1)` holding `'Y'`/`'N'`; read with `NVL(col,'N')`. |
| Status / type     | `<THING>_STATUS` / `<THING>_TYPE VARCHAR2`, value list documented in LLD. |
| Dates             | `DATE` for business dates; `TIMESTAMP` only when sub-second needed.   |
| Names / text      | `VARCHAR2(n CHAR)` — prefer `CHAR` length semantics for new tables.   |

### WHO / audit columns (mandatory on every table)
```sql
CREATED_BY        VARCHAR2(255 BYTE),
CREATION_DATE     DATE,
LAST_UPDATED_BY   VARCHAR2(255 BYTE),
LAST_UPDATE_DATE  DATE
```
Populated by the package layer from `P_USER` and `SYSDATE` (matches samples). Stored as the application username string, not a numeric user id.

## 5. PL/SQL identifiers

| Element              | Convention            | Example                         |
|----------------------|-----------------------|---------------------------------|
| Package              | `XX<MOD>_<NAME>_PKG`  | `XXLM_LEASE_PKG`                |
| Public program       | `VERB_NOUN`           | `CREATE_LEASE`, `ENABLE_SOURCE` |
| Private program      | `VERB_NOUN` (body only)| `CHK_DUPLICATE_NAME`           |
| Parameter            | `P_<name>`            | `P_LEASE_ID`, `P_USER`          |
| Local variable       | `L_<name>`            | `L_count`, `L_exists`           |
| Package global       | `G_<name>`            | `G_app_user`                    |
| Cursor               | `C_<name>` / `CUR_<name>` | `C_leases`                  |
| Constant             | `K_<name>` or `GC_<name>` | `K_FLAG_YES CONSTANT VARCHAR2(1):='Y'` |
| Record / collection type | `R_<name>` / `T_<name>` | `T_lease_lines`            |

> The samples mix `V_` and `L_` for locals. Standardize on **`L_`** for new code; leave existing `V_` in place unless a file is being refactored.

## 6. Standard package program signature

Every externally callable CRUD/action program follows the house signature, with the status contract upgraded (see `02-plsql-backend-standards.md`):
```sql
PROCEDure CREATE_LEASE
  ( P_... IN  ...,            -- business inputs
    P_USER        IN  VARCHAR2,        -- for WHO columns
    P_LEASE_ID    OUT NUMBER,          -- new surrogate key (create only)
    P_STATUS_CODE OUT VARCHAR2,        -- 'S' success / 'E' error  (NEW)
    P_MESSAGE     OUT VARCHAR2 );      -- human-readable message
```

## 7. APEX artifacts

| Artifact            | Convention                                              |
|---------------------|---------------------------------------------------------|
| Application alias   | `XX<MOD>` (e.g. `XXLM`)                                  |
| Application name    | `<Module> Management` (e.g. `Lease Management`)          |
| Page naming         | `<Entity> <Action>` (`Lease Header`, `Lease Search`)     |
| Region static id    | `<entity>_<purpose>` lowercase (`lease_header_form`)     |
| Page item           | `P<page>_<COLUMN>` (`P10_LEASE_ID`)                      |
| Application item    | `G_<NAME>` (`G_APP_USER`)                                |
| Process / DA names  | `VERB_NOUN` (`SAVE_LEASE`, `REFRESH_LINES`)              |
| LOV                 | `XX<MOD>_<NAME>_LOV`                                     |

## 8. Files in the repo

`Create Table XXLM_LEASE_HEADER.sql`, `XXLM_LEASE_PKG.sql` (spec+body), `XXLM_LEASE_SUMMARY_V.sql`. One object family per file; group by module folder under `database/<module>/`.
