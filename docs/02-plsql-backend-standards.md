# PL/SQL Backend Standards

Status: v1.0 — grounded in house samples. Goal: **all business logic lives in the DB**,
exposed as callable package procedures/functions that APEX (or any client) simply invokes.

This document shows each rule as **Current pattern (from your samples) → SDK pattern**, so
adoption is incremental. Legacy code keeps working; new code follows the SDK column.

---

## 1. Layering — packages are the API

```
APEX page / process  ──calls──►  XX<MOD>_<NAME>_PKG  (business API)
                                        │
                                        ├─ private helpers (validation, calc)
                                        └─ data access (SQL against XX<MOD>_* tables)
```

- One **business package** per entity/aggregate (`XXLM_LEASE_PKG`), matching the samples
  (`XXIP_SOURCES_PKG`).
- APEX contains **no business logic** — only calls to the package and binding of results.
- Cross-cutting helpers (logging, message lookup) live in shared utility packages
  (`XXLM_UTIL_PKG`, `XXLM_LOG_PKG`).

## 2. Status contract (upgrade the `P_STATUS` string)

Your samples return a single free-text `P_STATUS` that is `'SUCCESS'` or an error/message
string. Callers must string-compare, and messages carry typos (`'soucre'`, `'sourse'`).

**Current**
```sql
P_STATUS OUT VARCHAR2;            -- 'SUCCESS' | 'The provided source name already exists.' | error stack
```
**SDK**
```sql
P_STATUS_CODE OUT VARCHAR2,       -- 'S' = success, 'E' = handled error, 'W' = warning
P_MESSAGE     OUT VARCHAR2        -- human text, sourced from a message catalog (no inline typos)
```
- Callers test `P_STATUS_CODE = 'S'` (deterministic), then show `P_MESSAGE`.
- Keep a thin backward-compatible wrapper if existing APEX pages still read `P_STATUS`.
- User-facing text comes from `XX<MOD>_MESSAGES` (code → text), so wording/typos are fixed in one place and are translatable.

## 3. Transaction control (stop committing inside the API)

Samples `COMMIT` inside almost every procedure (124 commits) and never `ROLLBACK` (0).
That breaks atomicity when a caller orchestrates several operations, and leaves partial data
on error.

**Current**
```sql
   UPDATE ...;
   COMMIT;                        -- inside the low-level proc
   P_STATUS := 'SUCCESS';
EXCEPTION WHEN OTHERS THEN
   P_STATUS := DBMS_UTILITY.FORMAT_ERROR_STACK || ' - ' || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE;
```
**SDK**
```sql
   UPDATE ...;                    -- NO commit here
   P_STATUS_CODE := 'S';
EXCEPTION
   WHEN OTHERS THEN
      ROLLBACK;                   -- undo this unit of work
      XXLM_LOG_PKG.LOG_ERROR(...);            -- persist via autonomous txn (section 4)
      P_STATUS_CODE := 'E';
      P_MESSAGE     := XXLM_MSG_PKG.GET('LEASE_SAVE_FAILED');
```
- Low-level/business procedures **do not commit**. The **outermost** caller (an APEX process,
  a job, or a public "transaction" procedure) owns `COMMIT`/`ROLLBACK`.
- Never `COMMIT` and then continue work that might fail.

## 4. Error handling & logging

`WHEN OTHERS` is fine as a safety net but must **log and signal**, not silently swallow.

```sql
EXCEPTION
   WHEN OTHERS THEN
      ROLLBACK;
      XXLM_LOG_PKG.LOG_ERROR
        ( P_MODULE   => 'XXLM_LEASE_PKG.CREATE_LEASE',
          P_KEY      => P_LEASE_ID,
          P_ERROR    => DBMS_UTILITY.FORMAT_ERROR_STACK || ' - ' || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE,
          P_USER     => P_USER );
      P_STATUS_CODE := 'E';
      P_MESSAGE     := XXLM_MSG_PKG.GET('UNEXPECTED_ERROR');
```

Reference logging package (autonomous transaction so the log survives the caller's rollback):
```sql
CREATE OR REPLACE PACKAGE BODY APPS.XXLM_LOG_PKG AS
   PROCEDURE LOG_ERROR(P_MODULE VARCHAR2, P_KEY VARCHAR2, P_ERROR VARCHAR2, P_USER VARCHAR2) IS
      PRAGMA AUTONOMOUS_TRANSACTION;
   BEGIN
      INSERT INTO XXLM_ERROR_LOG(LOG_ID, MODULE_NAME, RECORD_KEY, ERROR_TEXT,
                                 CREATED_BY, CREATION_DATE)
      VALUES (XXLM_ERROR_LOG_SEQ.NEXTVAL, P_MODULE, P_KEY, SUBSTR(P_ERROR,1,4000),
              P_USER, SYSDATE);
      COMMIT;                      -- commits only the autonomous log unit
   END;
END XXLM_LOG_PKG;
/
```
- Validation failures (business rules) → `P_STATUS_CODE='E'` + message; no stack trace needed.
- Unexpected failures → log full stack via `XXLM_LOG_PKG`, return generic message.
- Use `RAISE_APPLICATION_ERROR(-20xxx, msg)` for deep raises that must abort a call chain.

## 5. Existence checks — `EXISTS`, not `COUNT(*)`

**Current**
```sql
SELECT COUNT(*) INTO L_EXISTS FROM XXIP_INTEGRATION_SOURCES WHERE ...;
IF L_EXISTS > 0 THEN ...
```
**SDK**
```sql
SELECT CASE WHEN EXISTS (SELECT 1 FROM XXLM_LEASE_HEADER WHERE LEASE_NO = P_LEASE_NO)
            THEN 'Y' ELSE 'N' END
  INTO L_EXISTS FROM DUAL;
IF L_EXISTS = 'Y' THEN ...
```
`EXISTS` stops at the first hit; `COUNT(*)` scans all matches. Material under 1K concurrency.

## 6. De-duplicate repeated logic

The name-normalization regex (`REGEXP_REPLACE(REGEXP_REPLACE(LOWER(...),'[0-9]',''),' {1,}','')`)
is copy-pasted across `CREATE_SOURCE` and `RENAME_SOURCE`. Extract once:
```sql
FUNCTION NORMALIZE_NAME(P_NAME VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
BEGIN
   RETURN REGEXP_REPLACE(REGEXP_REPLACE(LOWER(P_NAME),'[0-9]',''),' {1,}','');
END;
```
Private in the body; one place to fix or index (function-based index) later.

## 7. Set-based & bulk processing (none in samples today)

For multi-row work, avoid row-by-row loops:
```sql
-- read
SELECT * BULK COLLECT INTO L_rows FROM XXLM_LEASE_LINE WHERE LEASE_ID = P_LEASE_ID;
-- write
FORALL i IN 1 .. L_rows.COUNT
   UPDATE XXLM_LEASE_LINE SET ... WHERE LINE_ID = L_rows(i).LINE_ID;
```
Prefer a single set-based `INSERT ... SELECT` / `MERGE` / `UPDATE` over PL/SQL loops whenever
the logic allows. Use `BULK COLLECT ... LIMIT 1000` for large result sets to cap PGA.

## 8. Dynamic SQL & binds

25 `EXECUTE IMMEDIATE` uses exist (Integration/Catalog code). Rules:
- **Always bind** values with `USING`; never concatenate user input into SQL (injection + hard parse):
```sql
EXECUTE IMMEDIATE 'INSERT INTO '||L_table||' (ID) VALUES (:1)' USING P_id;   -- identifier built safely, value bound
```
- Validate any object name built into the statement with `DBMS_ASSERT.SIMPLE_SQL_NAME`.
- Static SQL is preferred; use dynamic only for genuinely variable identifiers.

## 9. Surrogate keys

Samples use a `_SEQ` + `BEFORE INSERT` trigger; some newer tables use `IDENTITY`. Either is
acceptable; for new tables prefer an identity/default so inserts need no trigger:
```sql
LEASE_ID NUMBER GENERATED BY DEFAULT ON NULL AS IDENTITY
```
If using a sequence, set `CACHE` (see performance playbook) — not `NOCACHE`.

## 10. Package skeleton (house style + SDK upgrades)

```sql
CREATE OR REPLACE PACKAGE APPS.XXLM_LEASE_PKG AS
   -- Public API. Backend-first: every action is callable from APEX with no logic in the page.
   PROCEDURE CREATE_LEASE(P_LEASE_NO IN VARCHAR2, P_USER IN VARCHAR2,
                          P_LEASE_ID OUT NUMBER,
                          P_STATUS_CODE OUT VARCHAR2, P_MESSAGE OUT VARCHAR2);
   FUNCTION  NEXT_DUE_DATE(P_LEASE_ID IN NUMBER) RETURN DATE DETERMINISTIC;
END XXLM_LEASE_PKG;
/
CREATE OR REPLACE PACKAGE BODY APPS.XXLM_LEASE_PKG AS
   -- ---- private helpers ----
   FUNCTION CHK_DUPLICATE(P_LEASE_NO VARCHAR2) RETURN BOOLEAN IS
      L_y VARCHAR2(1);
   BEGIN
      SELECT CASE WHEN EXISTS(SELECT 1 FROM XXLM_LEASE_HEADER WHERE LEASE_NO=P_LEASE_NO)
                  THEN 'Y' ELSE 'N' END INTO L_y FROM DUAL;
      RETURN L_y='Y';
   END;
   -- ---- public API ----
   PROCEDURE CREATE_LEASE(P_LEASE_NO IN VARCHAR2, P_USER IN VARCHAR2,
                          P_LEASE_ID OUT NUMBER,
                          P_STATUS_CODE OUT VARCHAR2, P_MESSAGE OUT VARCHAR2) IS
   BEGIN
      IF CHK_DUPLICATE(P_LEASE_NO) THEN
         P_STATUS_CODE := 'E'; P_MESSAGE := XXLM_MSG_PKG.GET('LEASE_DUP'); RETURN;
      END IF;
      INSERT INTO XXLM_LEASE_HEADER(LEASE_NO, CREATED_BY, CREATION_DATE,
                                    LAST_UPDATED_BY, LAST_UPDATE_DATE)
      VALUES (P_LEASE_NO, P_USER, SYSDATE, P_USER, SYSDATE)
      RETURNING LEASE_ID INTO P_LEASE_ID;
      P_STATUS_CODE := 'S';                     -- caller commits
   EXCEPTION
      WHEN OTHERS THEN
         ROLLBACK;
         XXLM_LOG_PKG.LOG_ERROR('XXLM_LEASE_PKG.CREATE_LEASE', P_LEASE_NO,
              DBMS_UTILITY.FORMAT_ERROR_STACK||' - '||DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, P_USER);
         P_STATUS_CODE := 'E'; P_MESSAGE := XXLM_MSG_PKG.GET('UNEXPECTED_ERROR');
   END CREATE_LEASE;

   FUNCTION NEXT_DUE_DATE(P_LEASE_ID IN NUMBER) RETURN DATE DETERMINISTIC IS
      L_d DATE;
   BEGIN
      SELECT MIN(DUE_DATE) INTO L_d FROM XXLM_LEASE_SCHEDULE
       WHERE LEASE_ID=P_LEASE_ID AND DUE_DATE>=TRUNC(SYSDATE);
      RETURN L_d;
   END;
END XXLM_LEASE_PKG;
/
```

## 11. Formatting

- 3-space indent, keywords upper-case, one statement per line (matches the Toad/QP5 formatting
  in the samples). Keep the `/* Formatted on ... */` header optional but consistent.
- `WHERE 1=1 AND ...` is acceptable house style for machine-generated/optional predicates.
