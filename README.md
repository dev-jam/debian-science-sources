# PsychoPy and OpenSesame Debian packages for trixie

The packaging of PsychoPy, OpenSesame, Sigmund Analyst and their Python
dependencies for Debian 13 (trixie), as published in the
[dev-jam apt repository](https://dev-jam.github.io/debian/) (component
`experimentation`). These are local builds by Bob Rosbag, not official
Debian packages.

Changes are made in this repository; the notes on decisions and tests are
kept separately.

## Contents

| Path | What |
| --- | --- |
| `<source>-debian/` | the `debian/` directory of one source package; unpack the upstream tarball and copy this directory into it as `debian/` |
| `scripts/build-src.sh` | builds one source package with sbuild for trixie and runs lintian |
| `scripts/wheel2deb.sh`, `scripts/build-wheels.sh` | repackage upstream wheels (compiled modules not in Debian) as .debs; `build-wheels.sh` holds the table of versions and options, empty since ffpyplayer became a source package |
| `scripts/chroot-tests/` | install tests in a clean trixie chroot (mmdebstrap, unshare mode, no root) |
| `scripts/step5/` | a test experiment for the PsychoPy backend |
| `scripts/check-pydeps` | checks a Python dependency closure against apt |

Source packages and their versions:

| Source package | Version |
| --- | --- |
| `datamatrix` | 1.0.20-0+devjam1 |
| `detect-indent` | 1.0.0-0+devjam1 |
| `ffpyplayer` | 4.5.4-0+devjam3 |
| `opensesame-core` | 4.1.25-0+devjam3 |
| `opensesame-extension-osweb` | 2.2.9.4-0+devjam1 |
| `opensesame-extension-sigmund` | 1.4.2-0+devjam1 |
| `opensesame-plugin-media-player-mpy` | 0.2.3-0+devjam3 |
| `opensesame-plugin-psychopy` | 0.8.0-0+devjam1 |
| `psychopy` | 2027.1.0~git20261126.958ba8f-0+devjam2 |
| `pyalsaaudio` | 0.11.0-2+devjam1 |
| `pyqt-code-editor` | 1.2.0-0+devjam2 |
| `python-bioread` | 2025.5.2-2+devjam2 |
| `python-expyriment` | 0.10.0+opensesame2-0+devjam2 |
| `python-fastnumbers` | 5.2.0+ds-0+devjam1 |
| `python-fileinspector` | 1.0.2-0+devjam1 |
| `python-freesimplegui` | 5.3.0.post1-1+devjam2 |
| `python-i2mc` | 2.2.8-1+devjam2 |
| `python-mediadecoder` | 0.2.3-0+devjam1 |
| `python-pipewire` | 0.2.3-2+devjam2 |
| `python-pseudorandom` | 0.3.2-0+devjam1 |
| `python-pygaze` | 0.8.8-0+devjam2 |
| `python-qnotifications` | 2.0.6-0+devjam1 |
| `python-rtcqs` | 0.6.7-2+devjam3 |
| `python-rusocsci` | 0.9.2-2+devjam2 |
| `python-titta` | 2.2.2-1+devjam2 |
| `python-tree-sitter` | 0.27.0-0+devjam1 |
| `python-tree-sitter-html` | 0.23.2-0+devjam2 |
| `python-tree-sitter-javascript` | 0.25.0-0+devjam2 |
| `python-tree-sitter-json` | 0.24.8-0+devjam2 |
| `python-tree-sitter-python` | 0.25.0-0+devjam2 |
| `python-tree-sitter-toml` | 0.7.0-0+devjam2 |
| `python-tree-sitter-yaml` | 0.7.2-0+devjam2 |
| `qdatamatrix` | 0.1.35-0+devjam1 |
| `ruff` | 0.17.6-0+devjam2 |
| `screeninfo` | 0.8.1-0+devjam3 |

`ruff` has a second orig tarball (component `vendor`, the Rust crates,
made with `ruff-debian/vendor.sh`) and builds with rustc from
trixie-backports, which `scripts/build-src.sh` does not do; see
`ruff-debian/README.source`.

## Building a source package

Requirements: Debian trixie with sbuild in unshare mode (`$chroot_mode =
'unshare'` in `~/.config/sbuild/config.pl`), lintian, devscripts.

1. Get the upstream tarball as `<source>_<version>.orig.tar.<ext>`: with
   `uscan --download-current-version` and the `watch` file, or for
   opensesame-core with `opensesame-core-debian/get-orig-source`, which
   makes it with `git archive` from one setting, `UPSTREAM_REF`
   (`release/X.Y.Z` from open-cogsci/OpenSesame by default, `staging` for
   the dev-jam fork).
2. Build:

   ```bash
   scripts/build-src.sh <source> <upstream-version> <orig tarball> <source>-debian
   ```

   The results go to `build/<source>/`. Some test suites need local debs
   of this repository as build-dependencies; pass them with
   `EXTRA_DEBS="a.deb b.deb"` (they are marked `<!nocheck>`).

Versions: packages not in Debian are `<upstream>-0+devjamN`; a published
version is never rebuilt with other contents, a change gets the next
revision.

## Licence

Each `debian/` directory carries its own `copyright` file. The scripts are
licensed under the GNU General Public License version 3 or later; see
`COPYING`.
