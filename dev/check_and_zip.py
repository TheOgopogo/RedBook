import glob, os, re, sys, zipfile
from lupa.lua51 import LuaRuntime

# Usage: python check_and_zip.py            parse + lint, rebuild RedBook_Test.zip and the current build's zip
#        python check_and_zip.py --release  the same, but first bump ## X-Build in RedBook.toc (use when a zip goes to testers)
D = r"D:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\RedBook"
RELEASE = "--release" in sys.argv
lua = LuaRuntime(unpack_returned_tuples=True)
load = lua.eval("loadstring")
bad = 0

# Direct invite calls are blocked as taint on this client; invites must go through ns.AttachSecureMacro (a /invite macro).
FORBIDDEN = re.compile(r"\b(InviteUnit|GuildInvite)\s*\(")
# SetUserPlaced throws on a frame that is not yet movable/resizable (this broke the book once); use ns.KeepOutOfLayoutCache.
USERPLACED = re.compile(r":SetUserPlaced\s*\(")

def code_part(line):
    stripped = line.lstrip()
    if stripped.startswith("--"):
        return ""
    cut = line.find(" --")
    return line if cut < 0 else line[:cut]

lua_files = sorted(glob.glob(os.path.join(D, "RedBook_*.lua")))
for p in lua_files:
    b = open(p, "rb").read()
    n = os.path.basename(p)
    if b.startswith(b"\xef\xbb\xbf"):
        print("BOM", n); bad += 1
    if any(c > 127 for c in b):
        print("NON-ASCII", n); bad += 1
    text = b.decode("latin-1")
    r = load(text, n)
    if isinstance(r, tuple):
        print("PARSE", n, r[1]); bad += 1
    for number, line in enumerate(text.splitlines(), 1):
        if FORBIDDEN.search(code_part(line)):
            print("LINT direct invite call (use ns.AttachSecureMacro)", "%s:%d" % (n, number)); bad += 1
        if USERPLACED.search(code_part(line)) and "KeepOutOfLayoutCache" not in text.splitlines()[number - 2]:
            print("LINT direct SetUserPlaced call (use ns.KeepOutOfLayoutCache)", "%s:%d" % (n, number)); bad += 1

# Every RedBook_*.lua must be listed in the toc and every toc entry must exist (a missed toc line silently loads nothing).
toc_path = os.path.join(D, "RedBook.toc")
toc_raw = open(toc_path, "rb").read()
toc = toc_raw.decode("utf-8-sig")
listed = [l.strip() for l in toc.splitlines() if l.strip() and not l.lstrip().startswith("#")]
on_disk = [os.path.basename(p) for p in lua_files]
for name in on_disk:
    if name not in listed:
        print("LINT file not in toc:", name); bad += 1
for name in listed:
    if not os.path.exists(os.path.join(D, name)):
        print("LINT toc entry missing on disk:", name); bad += 1

print("problems:", bad)
if bad == 0:
    if RELEASE:
        old = re.search(r"##\s*X-Build:\s*(\d+)", toc).group(1)
        new = str(int(old) + 1)
        updated = re.sub(r"(##\s*X-Build:\s*)\d+", lambda m: m.group(1) + new, toc_raw.decode("latin-1"), count=1)
        open(toc_path, "wb").write(updated.encode("latin-1"))
        toc = updated.encode("latin-1").decode("utf-8-sig")
        print("release: X-Build %s -> %s (add a CHANGELOG line for build %s)" % (old, new, new))
    version = re.search(r"##\s*Version:\s*(\S+)", toc).group(1)
    build = re.search(r"##\s*X-Build:\s*(\S+)", toc).group(1)
    files = ["RedBook.toc"] + on_disk + ["RedBook_Banner.tga", "RedBook_Logo.tga"]
    # RedBook_Test.zip is always the latest; RedBook_v<version>-b<build>.zip is the same build kept under its own name.
    for name in ("RedBook_Test.zip", "RedBook_v%s-b%s.zip" % (version, build)):
        with zipfile.ZipFile(os.path.join(D, name), "w", zipfile.ZIP_DEFLATED) as zf:
            for f in files:
                zf.write(os.path.join(D, f), f)
        print("zip rebuilt:", name, len(files), "files")
sys.exit(1 if bad else 0)
