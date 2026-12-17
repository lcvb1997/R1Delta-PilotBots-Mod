# For each AllStar file that overrides an R1Delta file, find the upstream (r1delta/deltamods)
# version closest to it: that is the base the AllStar edits were made on.
# usage: python -I allstar_base.py <repo> <outdir>
import subprocess, sys, os, difflib

repo, outdir = sys.argv[1], sys.argv[2]

def git(*a):
    return subprocess.run(["git", "-C", repo] + list(a), capture_output=True).stdout

files = git("ls-tree", "-r", "--name-only", "HEAD").decode().split("\n")
files = [f for f in files if f.startswith(("scripts/", "resource/")) and (f.endswith(".nut") or f.endswith(".txt") or f.endswith(".menu") or f.endswith(".set"))]

os.makedirs(outdir, exist_ok=True)
report = []
for f in files:
    revs = git("rev-list", "upstream/master", "--", f).decode().split()
    if not revs:
        report.append((f, "NEW", None, None))
        continue
    mine = git("show", "HEAD:" + f).decode("utf-8", "replace").splitlines()
    best = None
    seen = set()
    for r in revs[:400]:
        blob = git("rev-parse", r + ":" + f).decode().strip()
        if not blob or blob in seen:
            continue
        seen.add(blob)
        theirs = git("cat-file", "-p", blob).decode("utf-8", "replace").splitlines()
        sm = difflib.SequenceMatcher(None, mine, theirs, autojunk=False)
        n = sum(max(i2 - i1, j2 - j1) for t, i1, i2, j1, j2 in sm.get_opcodes() if t != "equal")
        if best is None or n < best[0]:
            best = (n, r, blob)
        if n == 0:
            break
    n, r, blob = best
    date = git("log", "-1", "--format=%ci", r).decode().strip()
    dst = os.path.join(outdir, f)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    open(dst, "wb").write(git("cat-file", "-p", blob))
    report.append((f, n, r[:8], date))

for f, n, r, d in report:
    print(f"{str(n):>5}  {r or '':8}  {d or '':25}  {f}")
