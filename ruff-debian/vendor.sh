#!/bin/bash
# Copyright (C) 2026 Bob Rosbag <mail@bobrosbag.nl>
# SPDX-License-Identifier: MIT
#
# vendor.sh - make the orig-vendor component tarball of ruff: the crates
# that Cargo.lock lists, as "cargo vendor" fetches them from crates.io,
# without the prebuilt binaries some of them carry.
#
# Usage: debian/vendor.sh <ruff-X.Y.Z.tar.gz (PyPI sdist)> <ruff_X.Y.Z.orig-vendor.tar.xz>
#
#   1. unpack the sdist and apply debian/patches/cargo-lock-sdist.patch (the
#      lock file without the workspace members the sdist leaves out);
#   2. cargo vendor --locked --versioned-dirs (needs network, crates.io);
#   3. delete prebuilt binaries: *.a, *.lib, *.o, *.so, *.dll, *.wasm. They
#      are Windows import libraries (windows_*), wasm objects (wit-bindgen,
#      psm's src/arch/wasm32.o) and wit-component's libdl.so stub; none is
#      used for a Linux build. Their entries leave .cargo-checksum.json;
#   4. pack vendor/ reproducibly (sorted, owner 0, mtimes clamped to the
#      sdist's PKG-INFO) with xz -6 -T1.
# The same sdist and crates give the same tarball, whatever Cargo version
# vendors them.
set -euo pipefail

[ $# -eq 2 ] || { sed -n '7,8p' "$0" | sed 's/^# //' >&2; exit 1; }
sdist=$(realpath "$1") out=$(realpath -m "$2")
debian=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

tar -xzf "$sdist" -C "$tmp"
top=$(find "$tmp" -mindepth 1 -maxdepth 1 -type d)
[ "$(printf '%s\n' "$top" | wc -l)" = 1 ] || { echo "sdist: not one top directory" >&2; exit 1; }
cd "$top"
patch -s -p1 <"$debian/patches/cargo-lock-sdist.patch"
CARGO_HOME=$tmp/cargo-home cargo vendor --locked --versioned-dirs --quiet vendor >/dev/null

python3 - vendor <<'PY'
import json, os, sys
BLOBS = (".a", ".lib", ".o", ".so", ".dll", ".wasm")
root = sys.argv[1]
removed = 0
for crate in sorted(os.listdir(root)):
    cdir = os.path.join(root, crate)
    gone = []
    for d, _, files in os.walk(cdir):
        for f in files:
            if f.endswith(BLOBS):
                p = os.path.join(d, f)
                os.remove(p)
                gone.append(os.path.relpath(p, cdir))
    if gone:
        cj = os.path.join(cdir, ".cargo-checksum.json")
        data = json.load(open(cj))
        for g in gone:
            del data["files"][g]
        with open(cj, "w") as fh:
            json.dump(data, fh, sort_keys=True, separators=(",", ":"))
        removed += len(gone)
print(f"vendor: {len(os.listdir(root))} crates, {removed} prebuilt files removed", file=sys.stderr)
PY

mtime=$(stat -c %Y PKG-INFO)
tar --sort=name --owner=0 --group=0 --numeric-owner --format=gnu \
    --mtime="@$mtime" --clamp-mtime -cf - vendor | xz -6 -T1 >"$out"
echo "$out"
