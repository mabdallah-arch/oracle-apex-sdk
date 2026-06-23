#!/usr/bin/env python3
"""
Alternative smoke test using python-oracledb (thin mode, no Oracle client needed).
Reads credentials from ../.env. Run from the oracle-apex-sdk folder:

    python mcp/scripts/connect_test.py

Outputs a single OK line and your DB identity. No secrets are printed.
"""
import os, sys, pathlib

def load_env(path):
    if not path.exists():
        sys.exit(f"Missing {path} — copy .env.example to .env and fill it in.")
    env = {}
    for line in path.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        v = v.strip()
        # strip a single layer of surrounding quotes if present
        if len(v) >= 2 and v[0] == v[-1] and v[0] in ("'", '"'):
            v = v[1:-1]
        env[k.strip()] = v
    return env

def main():
    root = pathlib.Path(__file__).resolve().parents[2]   # oracle-apex-sdk/
    # Optional: pass an env file name/path as the first argument, e.g.
    #   connect_test.py Credentials_PROD.env
    if len(sys.argv) > 1:
        arg = pathlib.Path(sys.argv[1])
        env_file = arg if arg.is_absolute() else (root / arg)
        if not env_file.exists():
            sys.exit(f"Env file not found: {env_file}")
    else:
        # Default: .env, or the first *.env the user created (not the template).
        env_file = root / ".env"
        if not env_file.exists():
            candidates = [p for p in root.glob("*.env") if not p.name.endswith(".example")]
            if candidates:
                env_file = candidates[0]
    print(f"Using env file: {env_file.name}")
    env = load_env(env_file)
    try:
        import oracledb
    except ImportError:
        sys.exit("pip install oracledb")

    dsn = env.get("DB_CONNECT_STRING") or f'{env["DB_HOST"]}:{env["DB_PORT"]}/{env["DB_SERVICE"]}'
    # Password: prefer secure prompt so special chars are never parsed from .env.
    pwd = env.get("DB_PASSWORD", "")
    if not pwd or pwd == "YOUR_SCHEMA_PASSWORD":
        import getpass
        pwd = getpass.getpass(f'Password for {env["DB_USER"]}@{dsn}: ')
    # This DBCS enforces Native Network Encryption (NNE), which the thin driver
    # cannot do — fall back to THICK mode using a local Oracle client.
    def enable_thick():
        candidates = []
        if env.get("ORACLE_CLIENT_LIB_DIR"):
            candidates.append(env["ORACLE_CLIENT_LIB_DIR"])
        candidates += [
            r"C:\Oracle_Client_21_9",
            r"C:\xe\product\21c\dbhomeXE\bin",
        ]
        for d in candidates:
            if os.path.isdir(d):
                try:
                    oracledb.init_oracle_client(lib_dir=d)
                    print(f"Thick mode enabled (client: {d})")
                    return True
                except Exception as e:
                    print(f"  thick init failed for {d}: {e}")
        return False

    print(f'Connecting as {env["DB_USER"]} to {dsn} ...')
    try:
        try:
            conn = oracledb.connect(user=env["DB_USER"], password=pwd, dsn=dsn)
        except oracledb.Error as e:
            if "DPY-3001" in str(e) or "Network Encryption" in str(e):
                print("Server requires Native Network Encryption -> switching to thick mode...")
                if not enable_thick():
                    sys.exit("No usable Oracle client found for thick mode. "
                             "Set ORACLE_CLIENT_LIB_DIR in your env file.")
                conn = oracledb.connect(user=env["DB_USER"], password=pwd, dsn=dsn)
            else:
                raise
        with conn:
            cur = conn.cursor()
            cur.execute("""select sys_context('USERENV','DB_NAME'),
                                  sys_context('USERENV','CON_NAME'),
                                  user, systimestamp from dual""")
            db, pdb, usr, ts = cur.fetchone()
            print(f"OK  db={db}  pdb={pdb}  user={usr}  time={ts}")
            try:
                cur.execute("select version_no from apex_release")
                print(f"APEX version: {cur.fetchone()[0]}")
            except Exception:
                print("APEX: apex_release not visible to this user (non-fatal)")
    except Exception as e:
        sys.exit(f"CONNECT FAILED: {type(e).__name__}: {e}")

if __name__ == "__main__":
    main()
