#!/usr/bin/env python3
"""The searches of `tools/searches.tsv` on this machine's apps (read only), with no history and Omarchy's
hide list: is the first result the one written down? A miss not marked as known fails."""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
LAUNCH = os.path.join(HERE, "..", "build", "launch")


def find(env, query):
    out = subprocess.run([LAUNCH, "--find", query, "--max", "3"], env=env, check=True, capture_output=True,
                         text=True, timeout=10).stdout
    return [line.split("\t")[2] for line in out.splitlines()]


def main():
    with tempfile.TemporaryDirectory() as state:
        env = dict(os.environ, XDG_STATE_HOME=state, LC_ALL="en_US.UTF-8")
        env.pop("LAUNCH_HIDES", None)
        listed = subprocess.run([LAUNCH, "--list"], env=env, check=True, capture_output=True, text=True,
                                timeout=10).stdout
        names = {line.split("\t")[1] for line in listed.splitlines()}
        hits = tried = bad = 0
        with open(os.path.join(HERE, "searches.tsv")) as table:
            rows = [line.rstrip("\n").split("\t") for line in table if line.strip() and not line.startswith("#")]
        for row in rows:
            query, wanted = row[0], row[1].split("|")
            known = len(row) > 2
            if not any(w.split(": ")[0] in names for w in wanted):
                print(f"search {query!r}: skipped, {row[1]} is not installed")
                continue
            tried += 1
            got = find(env, query)
            if got and got[0] in wanted:
                hits += 1
            else:
                print(f"search {query!r}: wanted {row[1]}, got {got}" + (f" (known: {row[2]})" if known else ""))
                bad += 0 if known else 1
        print(f"searches: {hits} of {tried} first")
        return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
