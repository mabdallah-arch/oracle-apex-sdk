@echo off
REM ---------------------------------------------------------------------------
REM Launch SQLcl with the THIN JDBC driver.
REM Your PATH has Oracle clients (C:\Oracle_Client_21_9, XE 21c) that make SQLcl
REM fall back to the OCI/thick driver and fail with "no ocijdbc23 in java.library.path".
REM This wrapper runs SQLcl in a clean env (no Oracle client, no ORACLE_HOME),
REM so it uses the pure-Java thin driver -> jdbc:oracle:thin.
REM
REM Usage:
REM   run-sqlcl.bat /nolog
REM   run-sqlcl.bat -S LM_DEV_DBCS @"C:\AI\Claude Code\oracle-apex-sdk\mcp\scripts\smoke-test.sql"
REM ---------------------------------------------------------------------------
setlocal
set "SQLCL_BIN=C:\Org\sqlcl-latest\sqlcl\bin"
set "JAVA_HOME=C:\Program Files\Java\jdk-17.0.5"

REM Clear anything that pushes SQLcl toward the OCI/thick driver
set "ORACLE_HOME="
set "TNS_ADMIN="
set "TWO_TASK="
set "LOCAL="

REM Minimal PATH: just SQLcl + JDK + core Windows
set "PATH=%SQLCL_BIN%;%JAVA_HOME%\bin;C:\WINDOWS\system32;C:\WINDOWS;C:\WINDOWS\System32\Wbem"

"%SQLCL_BIN%\sql.exe" %*
endlocal
