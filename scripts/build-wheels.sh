#!/bin/sh
# Copyright (C) 2026 Bob Rosbag <mail@bobrosbag.nl>
# SPDX-License-Identifier: GPL-3.0-or-later
#
# build-wheels.sh - download the PyPI wheels of this project's wheel2deb
# packages in one pip run and repackage each with scripts/wheel2deb.sh into
# build/<package>/, the wheel next to the .deb, followed by lintian (E/W).
#
# Usage: scripts/build-wheels.sh [<package> ...]
#   Without arguments all packages in the table below; otherwise only the
#   named ones (Debian package names, the third column of the table).
#   An older .deb of the same package in build/<package>/ is removed, so that
#   build/ keeps one version per package.
#
# The table holds what each package needs: the deb version (raise it to
# -0+devjamN+1 before rebuilding a package that was installed or published
# with the old one: a different deb with the same version confuses apt),
# extra Depends, and wheel2deb.sh's options. The wheel column is a PyPI name,
# or the URL of a wheel that is not on PyPI, pinned to a commit and with a
# #sha256= fragment, which pip checks.

set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
W2D=$here/scripts/wheel2deb.sh

# Not here (2026-11-27): python3-pyarrow, which debian-fastforward has as a
# real Debian build (26.0.1-1~ffwd13+u1) and which psychopy only suggests.
# Not here (2026-12-08): python3-expyriment, now the source package
# python-expyriment-debian (commit e925e44 of smathot/expyriment, the
# source of OpenSesame's 0.10.0+opensesame2 wheel).
# Not here (2026-12-08): python3-tree-sitter and the six grammars
# python3-tree-sitter-{html,javascript,json,python,toml,yaml}, now the
# source packages python-tree-sitter-debian (0.27.0) and
# python-tree-sitter-<grammar>-debian.
# Not here (2026-12-08): python3-fastnumbers, now the source package
# python-fastnumbers-debian (5.2.0+ds: the sdist without ipow.hpp).
# Not here (2026-12-08): python3-psychtoolbox, now Debian's own build: a
# backport of psychtoolbox-3 3.0.22.3+dfsg-4 from unstable
# (3.0.22.3+dfsg-4~bpo13+1, only python3-psychtoolbox is published).
# Not here (2026-12-08): ruff, now the source package ruff-debian
# (0.17.6-0+devjam2: the sdist plus the vendored crates, built with
# rustc 1.98 from trixie-backports).
# Not here (2026-12-08): python3-ffpyplayer, now the source package
# ffpyplayer-debian (4.5.4-0+devjam3: the sdist ported to FFmpeg 7, built
# against Debian's FFmpeg instead of the wheel's bundled nonfree FFmpeg 6).
# The table is empty now; the script stays for compiled modules that have
# no source build yet.
# wheel|version|package|deb version|extra Depends|options (VAR=value ...)
TABLE='
'

case "${1:-}" in
    -h|--help) sed -n '5,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
esac

# The rows to build.
ROWS=$(printf '%s\n' "$TABLE" | grep '|') || true
if [ -z "$ROWS" ]; then
    echo "the table is empty: no wheel packages to build" >&2
    [ $# -eq 0 ] || { echo "error: $1 is not in the table" >&2; exit 1; }
    exit 0
fi
if [ $# -gt 0 ]; then
    sel=
    for p in "$@"; do
        row=$(printf '%s\n' "$ROWS" | awk -F'|' -v p="$p" '$3 == p') || true
        [ -n "$row" ] || { echo "error: $p is not in the table" >&2; exit 1; }
        sel="$sel$row
"
    done
    ROWS=$(printf '%s' "$sel")
fi

WORK=$(mktemp -d)
trap 'rm -rf "${WORK:?}"' EXIT

# One pip run for every wheel. pip checks the hashes PyPI publishes.
# shellcheck disable=SC2046
pip download --no-deps --only-binary=:all: --python-version 3.13 \
    --platform manylinux_2_28_x86_64 --platform manylinux2014_x86_64 \
    -d "$WORK" $(printf '%s\n' "$ROWS" | awk -F'|' '{print ($1 ~ /:\/\//) ? $1 : $1 "==" $2}')

printf '%s\n' "$ROWS" | while IFS='|' read -r wheel version pkg debver extra opts; do
    case "$wheel" in
        *://*) norm=$(basename "${wheel%%#*}" | cut -d- -f1) ;;
        *) norm=$(printf '%s' "$wheel" | tr '-' '_') ;;
    esac
    whl=$(ls "$WORK/${norm}-${version}-"*.whl 2>/dev/null | head -n 1) || true
    [ -n "$whl" ] || { echo "error: no wheel for $wheel $version" >&2; exit 1; }
    out=$here/build/$pkg
    mkdir -p "$out"
    for old in "$out/${pkg}_"*.deb; do
        [ -e "$old" ] || continue
        case "$old" in *"_${debver}_"*) ;; *) echo "removing older $(basename "$old")"; rm -f "$old" ;; esac
    done
    cp "$whl" "$out/"
    echo "### $pkg $debver from $(basename "$whl")${opts:+ ($opts)}"
    # shellcheck disable=SC2086
    (cd "$out" && env $opts "$W2D" "$out/$(basename "$whl")" "$pkg" "$debver" "$extra")
    deb=$(ls "$out/${pkg}_${debver}_"*.deb)
    lintian -I -E --pedantic "$deb" 2>&1 | grep -E '^(E|W):' || echo "lintian: no E/W"
done
