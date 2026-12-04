#!/usr/bin/env python3
"""Regenerate flex's compiled-in skeletons for winflexbison.

Does what upstream's src/mkskel.sh and the flexlexer-flex.h rule in
src/Makefile.am do, without sh or sed:

    cpp-flex.h, c99-flex.h, go-flex.h   from  <lang>-flex.skl  (through m4 -P)
    flexlexer-flex.h                    from  FlexLexer.h

Run it after any change to a .skl file, to flexint_shared.h, tables_shared.h,
tables_shared.c (all pulled into cpp-flex.skl) or to FlexLexer.h:

    python flex/mkskel.py [--m4 PATH]

It needs GNU m4 (MSYS2's /usr/bin/m4.exe is found by default). Inputs are read
with CRLF turned into LF, so a Windows checkout gives the same output as a Unix
one; outputs are written with LF.
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "src")
LANGS = ("cpp", "c99", "go")


def flex_version(src):
    """Read the version from config.h, e.g. (2, 7, 16)."""
    with open(os.path.join(src, "config.h"), encoding="utf-8") as f:
        m = re.search(r'^#define VERSION "(\d+)\.(\d+)\.(\d+)"', f.read(), re.M)
    if not m:
        sys.exit("mkskel.py: no VERSION in config.h")
    return m.groups()


def c_lines(text):
    """Each line as a C string element, the way mkskel.sh's last sed does."""
    out = []
    for line in text.split("\n")[:-1] if text.endswith("\n") else text.split("\n"):
        line = line.replace("\\", "\\\\").replace('"', '\\"')
        out.append('  "' + line + '",\n')
    return "".join(out)


def read_lf(path):
    with open(path, encoding="utf-8", newline="") as f:
        return f.read().replace("\r\n", "\n")


def write_lf(path, text):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def skeleton(lang, m4, workdir, version):
    text = read_lf(os.path.join(workdir, lang + "-flex.skl"))
    text = text.replace("4_", "a4_").replace("m4preproc_", "m4_")
    major, minor, sub = version
    res = subprocess.run(
        [m4, "-P", "-I", workdir,
         "-DFLEX_MAJOR_VERSION=" + major,
         "-DFLEX_MINOR_VERSION=" + minor,
         "-DFLEX_SUBMINOR_VERSION=" + sub],
        input=text.encode("utf-8"), stdout=subprocess.PIPE, check=True)
    text = res.stdout.decode("utf-8").replace("\r\n", "\n")
    lines = [l for l in text.split("\n") if not l.startswith("%#")]
    text = "\n".join(lines)
    text = text.replace("m4_", "m4preproc_").replace("a4_", "4_")
    out = c_lines(text)
    # chkskel.sh: a skeleton has exactly six %% section lines.
    n = sum(1 for l in out.splitlines() if l.startswith('  "%%'))
    if n != 6:
        sys.exit("mkskel.py: %s-flex.skl has %d %%%% lines, want 6" % (lang, n))
    return out


def find_m4(given):
    for cand in (given, shutil.which("m4"), r"C:\msys64\usr\bin\m4.exe"):
        if cand and os.path.isfile(cand):
            return cand
    sys.exit("mkskel.py: GNU m4 not found; pass --m4")


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--m4", help="path to GNU m4")
    ap.add_argument("--src", default=SRC, help="flex src directory")
    args = ap.parse_args()
    m4 = find_m4(args.m4)
    version = flex_version(args.src)

    # m4 includes flexint_shared.h etc. by name, so give it LF copies.
    with tempfile.TemporaryDirectory() as work:
        for name in os.listdir(args.src):
            if name.endswith((".skl", ".h", ".c")):
                write_lf(os.path.join(work, name),
                         read_lf(os.path.join(args.src, name)))
        for lang in LANGS:
            write_lf(os.path.join(args.src, lang + "-flex.h"),
                     skeleton(lang, m4, work, version))

    write_lf(os.path.join(args.src, "flexlexer-flex.h"),
             c_lines(read_lf(os.path.join(args.src, "FlexLexer.h"))))
    print("mkskel.py: wrote %s-flex.h and flexlexer-flex.h (flex %s)"
          % ("-flex.h, ".join(LANGS), ".".join(version)))


if __name__ == "__main__":
    main()
