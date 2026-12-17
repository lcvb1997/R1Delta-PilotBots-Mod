# Rebase the AllStar addon onto the installed R1Delta: for each file it overrides, 3-way merge
# (ours = installed R1Delta file, base = the upstream version AllStar started from, theirs = AllStar).
# Files AllStar copied unchanged are left out, so the installed version is used.
# usage: python -I allstar_rebase.py <allstar repo> <base dir> <r1delta dir> <out dir>
import subprocess, sys, os, shutil

repo, basedir, r1d, out = sys.argv[1:5]
if os.path.exists(out):
    shutil.rmtree(out)

def walk(root):
    for d, _, fs in os.walk(root):
        if ".git" in d.split(os.sep):
            continue
        for f in fs:
            yield os.path.relpath(os.path.join(d, f), root).replace("\\", "/")

for rel in sorted(walk(repo)):
    if rel.startswith(".git"):
        continue
    src = os.path.join(repo, rel)
    dst = os.path.join(out, rel)
    base = os.path.join(basedir, rel)
    ours = os.path.join(r1d, rel)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if not os.path.exists(base):
        shutil.copyfile(src, dst)
        continue
    if not os.path.exists(ours):
        print("NO-INSTALLED  " + rel)
        shutil.copyfile(src, dst)
        continue
    if open(base, "rb").read().replace(b"\r\n", b"\n") == open(src, "rb").read().replace(b"\r\n", b"\n"):
        print("UNCHANGED     " + rel + "  (left out)")
        continue
    raw_ours = open(ours, "rb").read()
    crlf = b"\r\n" in raw_ours
    lf = lambda p: open(p, "rb").read().replace(b"\r\n", b"\n")
    tmp, tb, tt = dst + ".ours", dst + ".base", dst + ".theirs"
    open(tmp, "wb").write(raw_ours.replace(b"\r\n", b"\n"))
    open(tb, "wb").write(lf(base))
    open(tt, "wb").write(lf(src))
    r = subprocess.run(["git", "merge-file", "-L", "r1delta", "-L", "base", "-L", "allstar", tmp, tb, tt])
    data = open(tmp, "rb").read()
    if crlf:
        data = data.replace(b"\n", b"\r\n")
    open(dst, "wb").write(data)
    for p in (tmp, tb, tt):
        os.remove(p)
    print(("CONFLICTS %-3d " % r.returncode if r.returncode else "merged        ") + rel)
