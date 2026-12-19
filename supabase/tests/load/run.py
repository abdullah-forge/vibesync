"""Load test: 200 people using VibeSync at once, against a local Postgres with the real rules.

Every action runs the way PostgREST runs a request: one transaction, signed in as one of the
200 people, through the row level security, triggers and rate limits in schema.sql.
15 connections stand in for the Supabase connection pool.

    python supabase/tests/load/run.py [--port 55432] [--seconds 60]

It makes a throwaway database (vs_load). Never point it at the real project: it writes
thousands of fake votes and messages.
"""
import argparse
import glob
import os
import re
import statistics
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ACTIONS = [  # (script, weight, what it is)
    ('feed', 30, 'open Home (battle feed + my votes)'),
    ('vote', 20, 'vote in a battle'),
    ('like', 15, 'like or unlike a song'),
    ('library', 10, 'open the library'),
    ('inbox', 10, 'pick up and clear messages'),
    ('friends', 10, 'open Friends'),
    ('send', 5, 'send a chat message'),
]
PHASES = [  # (name, transactions a second or None for flat out)
    ('Normal: 200 people, one tap each every 3 s', 67),
    ('Busy: ten times that', 670),
    ('Flat out: as fast as it goes', None),
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--port', default='55432')
    ap.add_argument('--host', default='127.0.0.1')
    ap.add_argument('--user', default='postgres')
    ap.add_argument('--bin', default='C:/Program Files/PostgreSQL/16/bin')
    ap.add_argument('--seconds', type=int, default=60)
    ap.add_argument('--clients', type=int, default=15)
    a = ap.parse_args()
    conn = ['-h', a.host, '-p', a.port, '-U', a.user]
    tool = lambda name: os.path.join(a.bin, name)
    db = 'vs_load'

    subprocess.run([tool('dropdb'), *conn, '--if-exists', db], check=True)
    subprocess.run([tool('createdb'), *conn, db], check=True)
    r = subprocess.run([tool('psql'), *conn, '-q', '-v', 'ON_ERROR_STOP=1', '-f', os.path.join(HERE, 'setup.sql'), db],
                       capture_output=True, text=True)
    if r.returncode:
        sys.exit('setup failed:\n' + r.stderr[-2000:])
    print('Loaded 200 people, 300 battles, 1,000 friendships.\n')

    ok = True
    for name, rate in PHASES:
        subprocess.run([tool('psql'), *conn, '-q', '-c', 'delete from public.action_log; delete from load.refused', db], check=True)
        out = tempfile.mkdtemp(prefix='vs_load_')
        cmd = [tool('pgbench'), *conn, '-n', '-c', str(a.clients), '-j', '4', '-T', str(a.seconds),
               '-l', '--log-prefix', os.path.join(out, 'tx')]
        if rate:
            cmd += ['-R', str(rate)]
        for script, weight, _ in ACTIONS:
            cmd += ['-f', f'{os.path.join(HERE, script + ".sql")}@{weight}']
        r = subprocess.run(cmd + [db], capture_output=True, text=True)
        tps = re.search(r'tps = ([\d.]+)', r.stdout)
        failed = re.search(r'number of failed transactions: (\d+)', r.stdout)
        aborted = re.findall(r'client \d+ aborted.*', r.stderr)
        print(f'== {name}')
        print(f'   {float(tps.group(1)):.0f} actions a second' if tps else '   no result')
        lat = {i: [] for i in range(len(ACTIONS))}
        for f in glob.glob(os.path.join(out, 'tx*')):
            for line in open(f):
                p = line.split()
                if len(p) >= 4 and p[2].isdigit():
                    lat[int(p[3])].append(int(p[2]) / 1000)
        print(f'   {"action":38} {"count":>7} {"median":>8} {"p95":>8} {"p99":>8}  (ms)')
        for i, (script, _, what) in enumerate(ACTIONS):
            xs = sorted(lat[i])
            if not xs:
                continue
            q = lambda f: xs[min(len(xs) - 1, int(f * len(xs)))]
            print(f'   {what:38} {len(xs):7} {statistics.median(xs):8.1f} {q(.95):8.1f} {q(.99):8.1f}')
        refused = subprocess.run([tool('psql'), *conn, '-At', '-c', 'select count(*) from load.refused', db],
                                 capture_output=True, text=True).stdout.strip()
        if refused != '0':
            print(f'   {refused} messages refused by the 30-a-minute limit (expected only flat out)')
        if (failed and failed.group(1) != '0') or aborted or r.returncode:
            ok = False
            print('   PROBLEMS:', failed.group(0) if failed else '', *aborted[:3], r.stderr[-600:])
        print()
    sys.exit(0 if ok else 1)


if __name__ == '__main__':
    main()
