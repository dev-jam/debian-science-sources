#!/usr/bin/python3
# Copyright (C) 2026 Bob Rosbag <debian@bobrosbag.nl>
# SPDX-License-Identifier: MIT
"""Write the "Files: vendor/..." stanzas of debian/copyright.

Usage: debian/copyright-vendor.py <vendor dir> debian/copyright

One stanza per crate in the vendor directory (the "vendor" orig
component, see README.source): the licence from the crate's Cargo.toml
(SPDX, converted to the copyright-format names below), the copyright
lines from its licence files, or else its authors from Cargo.toml.
EXTRA adds stanzas for files in a crate under another licence. The
stanzas replace those between the first and the last "Files: vendor/"
stanza in debian/copyright; everything else stays as it is. Fails when a
licence has no stand-alone License paragraph.
"""
import os
import re
import sys
import tomllib

NAMES = {
    "MIT": "Expat",
    "LGPL-2.1-or-later": "LGPL-2.1+",
    "Apache-2.0 WITH LLVM-exception": "Apache-2.0 with LLVM exception",
}

# Files in a crate under another licence than the crate's own, after the
# stanza of that crate (later stanzas win). Keyed by the crate directory.
EXTRA = {
    "tikv-jemalloc-sys-0.6.1+5.3.0-1-ge13ca993e8ccb9ba9847cc330696e02839f328f7": [
        ("jemalloc/*",
         "2002-present Jason Evans <jasone@canonware.com>\n"
         "2007-2012 Mozilla Foundation\n"
         "2009-present Facebook, Inc.",
         "BSD-2-Clause",
         "jemalloc, built into ruff as its memory allocator (see\n"
         "jemalloc/COPYING)."),
        ("jemalloc/build-aux/config.guess jemalloc/build-aux/config.sub",
         "1992-2021 Free Software Foundation, Inc.",
         "GPL-3+ with autoconf exception",
         None),
    ],
    "zstd-sys-2.1.2+zstd.1.5.7": [
        ("zstd/*",
         "Meta Platforms, Inc. and affiliates.",
         "BSD-3-Clause or GPL-2",
         "zstd, which offers either licence (zstd/LICENSE, zstd/COPYING)."),
    ],
    "rust-stemmers-1.2.0": [
        ("test_data/voc_ar.txt test_data/res_ar.txt",
         "2013 Mohammed Attia",
         "GPL-3+",
         "Test data from the \"Arabic Wordlist for Spellchecking\" 1.6\n"
         "(test_data/README, test_data/LICENSE)."),
    ],
}

COMMENTS = {
    "crossbeam-channel-0.5.15":
        "LICENSE-THIRD-PARTY gives the licences of the Go and Rust code\n"
        "this crate adapted, and of matching.go (CC-BY-3.0).",
    "cfg_aliases-0.2.1":
        "NOTICES.md: the cfg_aliases! macro is adapted from\n"
        "tectonic_cfg_support (Expat).",
}

LICENCE_FILE = re.compile(r"^(licen[cs]e|copying|copyright|unlicense|notices?)", re.I)
COPYRIGHT = re.compile(r"^\s*Copyright\b(?!\s+(?:notice|license|holders?|owner))\s*(.*)$")
TEMPLATE = re.compile(r"\[yyyy\]|\{yyyy\}|<year>|\[name of|\{name of|<copyright holders>"
                      r"|Free Software Foundation|Unicode, Inc\.$")


def spdx_to_dep5(expr):
    """SPDX expression to copyright-format: OR -> or, AND -> and; an AND
    over an OR group is written ", and" (copyright-format precedence)."""
    expr = expr.replace("/", " OR ")
    tokens = re.findall(r"\(|\)|[^\s()]+", expr)
    pos = 0

    def peek():
        return tokens[pos] if pos < len(tokens) else None

    def atom():
        nonlocal pos
        if peek() == "(":
            pos += 1
            node = parse_or()
            assert tokens[pos] == ")", expr
            pos += 1
            return node
        name = tokens[pos]
        pos += 1
        if peek() == "WITH":
            name = f"{name} WITH {tokens[pos + 1]}"
            pos += 2
        return ("lic", NAMES.get(name, name))

    def parse_and():
        nonlocal pos
        kids = [atom()]
        while peek() == "AND":
            pos += 1
            kids.append(atom())
        return kids[0] if len(kids) == 1 else ("and", kids)

    def parse_or():
        nonlocal pos
        kids = [parse_and()]
        while peek() == "OR":
            pos += 1
            kids.append(parse_and())
        return kids[0] if len(kids) == 1 else ("or", kids)

    def flat(node):
        if node[0] == "lic":
            return node
        kids = []
        for k in map(flat, node[1]):
            for kk in (k[1] if k[0] == node[0] else [k]):
                if kk not in kids:
                    kids.append(kk)
        return kids[0] if len(kids) == 1 else (node[0], kids)

    def render(node):
        if node[0] == "lic":
            return node[1]
        if node[0] == "or":
            return " or ".join(map(render, node[1]))
        sep = ", and " if any(k[0] == "or" for k in node[1]) else " and "
        return sep.join(map(render, node[1]))

    tree = parse_or()
    assert pos == len(tokens), expr
    return render(flat(tree))


def copyright_lines(path, name, authors):
    found = []
    for f in sorted(os.listdir(path)):
        p = os.path.join(path, f)
        if not (os.path.isfile(p) and LICENCE_FILE.match(f)):
            continue
        with open(p, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                m = COPYRIGHT.match(line)
                if not m or TEMPLATE.search(line):
                    continue
                s = re.sub(r"^(\(c\)|©)\s*", "", m.group(1).strip(), flags=re.I)
                s = re.sub(r"\s*All rights reserved\.?$", "", s, flags=re.I).rstrip(" .,")
                if s and re.search(r"[A-Za-z]", s) and s not in found:
                    found.append(s)
    if found:
        return found
    names = [re.sub(r"\s*<[^>]*>", "", a).strip() for a in authors]
    names = [n for n in names if n]
    return names or [f"the {name} developers"]


def stanza(files, copyrights, licence, comment=None):
    out = [f"Files: {files}", "Copyright: " + "\n ".join(copyrights), f"License: {licence}"]
    if comment:
        out.append("Comment: " + "\n ".join(comment.split("\n")))
    return "\n".join(out)


def main(vendor, copyright_path):
    stanzas, used = [], set()
    for d in sorted(os.listdir(vendor)):
        path = os.path.join(vendor, d)
        with open(os.path.join(path, "Cargo.toml"), "rb") as fh:
            pkg = tomllib.load(fh)["package"]
        licence = spdx_to_dep5(pkg["license"])
        stanzas.append(stanza(f"vendor/{d}/*", copyright_lines(path, pkg["name"], pkg.get("authors", [])),
                              licence, COMMENTS.get(d)))
        for files, cr, lic, comment in EXTRA.get(d, []):
            files = " ".join(f"vendor/{d}/{f}" for f in files.split())
            stanzas.append(stanza(files, cr.split("\n"), lic, comment))
    for s in stanzas:
        lic = re.search(r"^License: (.*)$", s, re.M).group(1)
        used.update(x.strip() for x in re.split(r",? and | or ", lic))

    text = open(copyright_path, encoding="utf-8").read()
    paras = text.rstrip("\n").split("\n\n")
    idx = [i for i, p in enumerate(paras) if p.startswith("Files: vendor/")]
    if not idx:
        sys.exit("no 'Files: vendor/' stanza in " + copyright_path)
    paras[idx[0]:idx[-1] + 1] = stanzas
    have = {p.split("\n", 1)[0][len("License: "):] for p in paras if p.startswith("License: ")}
    missing = sorted(used - have)
    if missing:
        sys.exit("no License paragraph for: " + ", ".join(missing))
    with open(copyright_path, "w", encoding="utf-8") as fh:
        fh.write("\n\n".join(paras) + "\n")
    print(f"{len(stanzas)} vendor stanzas, licences: {', '.join(sorted(used))}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__.split("\n\n")[1])
    main(*sys.argv[1:])
