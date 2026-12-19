"""Runs every *_test.sql here against a local Postgres 16, each in a fresh database.

Usage: python supabase/tests/run.py [--port 55432] [--psql PATH] [name ...]
Each suite prints PASS/FAIL lines through t.is (see _stub.sql). Exits 1 on any FAIL,
any unexpected SQL error, or a suite that printed no results.
"""
import argparse
import os
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
DEFAULT_BIN = r"C:\Program Files\PostgreSQL\16\bin" if os.name == "nt" else "/usr/bin"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", default=os.environ.get("PGPORT", "55432"))
    ap.add_argument("--host", default=os.environ.get("PGHOST", "127.0.0.1"))
    ap.add_argument("--user", default=os.environ.get("PGUSER", "postgres"))
    ap.add_argument("--bin", default=os.environ.get("PGBIN", DEFAULT_BIN))
    ap.add_argument("names", nargs="*")
    a = ap.parse_args()
    conn = ["-h", a.host, "-p", str(a.port), "-U", a.user]
    tool = lambda name: str(Path(a.bin) / name)

    suites = sorted(HERE.glob("*_test.sql"))
    if a.names:
        suites = [s for s in suites if any(n in s.stem for n in a.names)]
    total_pass = total_fail = 0
    broken = []
    for suite in suites:
        db = "vs_" + suite.stem
        subprocess.run([tool("dropdb"), *conn, "--if-exists", db], check=True, capture_output=True)
        subprocess.run([tool("createdb"), *conn, db], check=True, capture_output=True)
        out = subprocess.run(
            [tool("psql"), "-X", *conn, "-d", db, "-f", str(suite)],
            capture_output=True, text=True, encoding="utf-8", errors="replace",
        )
        lines = (out.stdout + out.stderr).splitlines()
        passes = [l for l in lines if "NOTICE:  PASS" in l]
        fails = [l for l in lines if "NOTICE:  FAIL" in l]
        # Errors outside t.err are setup mistakes, except the known harmless ones.
        errors = [l for l in lines if re.search(r"\b(ERROR|FATAL):", l)]
        print(f"{suite.stem}: {len(passes)} passed, {len(fails)} failed")
        for l in fails + errors:
            print("   ", l.split("NOTICE:  ")[-1].split("ERROR:  ")[-1])
        total_pass += len(passes)
        total_fail += len(fails)
        if errors or not passes:
            broken.append(suite.stem)
        subprocess.run([tool("dropdb"), *conn, "--if-exists", db], capture_output=True)
    print(f"\n{total_pass} passed, {total_fail} failed" + (f", broken: {', '.join(broken)}" if broken else ""))
    return 1 if total_fail or broken else 0


if __name__ == "__main__":
    sys.exit(main())
