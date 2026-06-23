-- Smoke test: confirms SQLcl can reach the DB and who you are connected as.
-- Run:  sql -S xxlm_dev @scripts\smoke-test.sql
set heading on
set feedback off
set linesize 200
column status format a8
column db_name format a25
column db_user format a20
column server_time format a22

select 'OK'                                   as status,
       sys_context('USERENV','DB_NAME')       as db_name,
       sys_context('USERENV','CON_NAME')      as pdb,
       user                                   as db_user,
       to_char(systimestamp,'YYYY-MM-DD HH24:MI:SS') as server_time
from   dual;

-- APEX availability check (apex_release is publicly readable; ignore error if absent)
whenever sqlerror continue
select version_no as apex_version from apex_release;
whenever sqlerror exit

prompt
prompt === Smoke test complete. STATUS=OK above means the connection works. ===
