# Replace the conflict blocks of a merged file, in order, with the given texts.
# usage: python -I resolve.py <file> <resolutions.json>   (a JSON list of strings, "\n" line ends)
import sys, json, re

path, res = sys.argv[1], json.load(open(sys.argv[2], encoding="utf-8"))
raw = open(path, "rb").read()
utf16 = raw[:2] == b"\xff\xfe"
text = raw.decode("utf-16" if utf16 else "utf-8", "surrogateescape" if not utf16 else "strict")
crlf = "\r\n" in text
text = text.replace("\r\n", "\n")
blocks = list(re.finditer(r"^<<<<<<< [^\n]*\n.*?^>>>>>>> [^\n]*\n", text, re.S | re.M))
assert len(blocks) == len(res), (len(blocks), len(res))
for m, r in reversed(list(zip(blocks, res))):
    if r and not r.endswith("\n"):
        r += "\n"
    text = text[:m.start()] + r + text[m.end():]
assert "<<<<<<<" not in text and "\n=======\n" not in text
if crlf:
    text = text.replace("\n", "\r\n")
open(path, "wb").write(b"\xff\xfe" + text.encode("utf-16-le") if utf16 else text.encode("utf-8", "surrogateescape"))
print("resolved", len(res), path)
