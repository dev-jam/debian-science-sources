#!/bin/sh
# Copyright (C) 2026 Bob Rosbag <debian@bobrosbag.nl>
# SPDX-License-Identifier: Expat
#
# repack.sh - make the +ds orig tarball from the PyPI sdist: the files in
# Files-Excluded of debian/copyright are left out (see README.source).
# The result depends only on the sdist: names sorted, owner 0, mtimes
# clamped to the sdist's PKG-INFO.
#
# Usage: debian/repack.sh fastnumbers-<version>.tar.gz <out>.tar.xz
set -eu
[ $# -eq 2 ] || { sed -n '9p' "$0" | sed 's/^# //'; exit 1; }
in=$(realpath "$1")
out=$2
here=$(cd "$(dirname "$0")" && pwd)
excluded=$(sed -n '/^Files-Excluded:/,/^[^ ]/{s/^Files-Excluded://;/^[^ ]/d;p}' "$here/copyright")
[ -n "$excluded" ] || { echo "no Files-Excluded in $here/copyright" >&2; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
tar -xzf "$in" -C "$tmp"
top=$(ls "$tmp")
[ "$(echo "$top" | wc -l)" = 1 ] || { echo "$1 has more than one top directory" >&2; exit 1; }
for f in $excluded; do
    [ -e "$tmp/$top/$f" ] || { echo "not in $1: $f" >&2; exit 1; }
    rm -r "${tmp:?}/$top/$f"
done
mtime=$(stat -c %Y "$tmp/$top/PKG-INFO")
mv "$tmp/$top" "$tmp/$top+ds"
tar -C "$tmp" --sort=name --owner=0 --group=0 --numeric-owner --format=gnu \
    --mtime="@$mtime" --clamp-mtime -cf - "$top+ds" | xz -6 -T1 -c >"$out"
