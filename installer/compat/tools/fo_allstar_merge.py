# Merge the files both Frontier Overhaul and AllStar override: AllStar's changes (its file against
# the upstream R1Delta version it started from) applied on top of FO's file.
# usage: python -I fo_allstar_merge.py <list> <fo dir> <allstar repo> <allstar base dir> <out dir>
import subprocess, sys, os, shutil

lst, fo, asrepo, asbase, out = sys.argv[1:6]

def read(p):
    b = open(p, "rb").read()
    if b[:2] in (b"\xff\xfe", b"\xfe\xff"):
        return b.decode("utf-16").replace("\r\n", "\n"), "utf-16"
    return b.decode("utf-8", "surrogateescape").replace("\r\n", "\n"), "utf-8"

def write(p, text, enc, crlf):
    if crlf:
        text = text.replace("\n", "\r\n")
    data = b"\xff\xfe" + text.encode("utf-16-le") if enc == "utf-16" else text.encode("utf-8", "surrogateescape")
    open(p, "wb").write(data)

for rel in open(lst).read().split():
    f, a, base = os.path.join(fo, rel), os.path.join(asrepo, rel), os.path.join(asbase, rel)
    dst = os.path.join(out, rel)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if open(f, "rb").read() == open(a, "rb").read():
        print("SAME          " + rel)
        shutil.copyfile(f, dst)
        continue
    if not rel.endswith((".nut", ".txt", ".set", ".menu")):
        print("BINARY-DIFF   " + rel)
        continue
    if not os.path.exists(base):
        print("NO-BASE       " + rel)
        continue
    raw = open(f, "rb").read()
    crlf = b"\r\n" in raw
    tf, enc = read(f)
    tb, _ = read(base)
    ta, _ = read(a)
    tmp = dst + ".w"
    os.makedirs(tmp, exist_ok=True)
    for n, t in (("o", tf), ("b", tb), ("t", ta)):
        open(os.path.join(tmp, n), "w", encoding="utf-8", errors="surrogateescape", newline="\n").write(t)
    r = subprocess.run(["git", "merge-file", "-L", "fo", "-L", "base", "-L", "allstar",
                        os.path.join(tmp, "o"), os.path.join(tmp, "b"), os.path.join(tmp, "t")])
    merged = open(os.path.join(tmp, "o"), encoding="utf-8", errors="surrogateescape").read()
    write(dst, merged, enc, crlf)
    shutil.rmtree(tmp)
    print(("CONFLICTS %-3d " % r.returncode if r.returncode else "merged        ") + rel)
