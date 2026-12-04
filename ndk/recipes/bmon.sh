# bmon: bandwidth monitor and rate estimator (netlink statistics through libnl-route), ncurses
VERSION=5.0
URL=https://github.com/tgraf/bmon/archive/refs/tags/v$VERSION.tar.gz
TARBALL=bmon-$VERSION.tar.gz
SHA256=cd7f5fb366a8c32c0e33c79a5daae78edd273993d0edf1036638f269400cf012
CHECKSUM_SOURCE="no upstream checksum or signature published for v$VERSION (commit f713731c1a5df48a64cfb361ad6ed5fd059c0a54); GitHub tag archive, sha256 pinned at download (same as termux-packages packages/bmon)"
LICENSE="BSD-2-Clause AND MIT"
DEPS="libconfuse libnl ncurses"
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices include/bmon/attr.h include/bmon/bmon.h include/bmon/compile-fixes.h \
    include/bmon/conf.h include/bmon/config.h include/bmon/element.h include/bmon/element_cfg.h include/bmon/graph.h \
    include/bmon/group.h include/bmon/history.h include/bmon/input.h include/bmon/module.h include/bmon/output.h \
    include/bmon/unit.h include/bmon/utils.h src/attr.c src/bmon.c src/conf.c src/element.c src/element_cfg.c \
    src/graph.c src/group.c src/history.c src/in_dummy.c src/in_netlink.c src/in_null.c src/in_proc.c src/input.c \
    src/module.c src/out_ascii.c src/out_curses.c src/out_format.c src/out_json.c src/out_null.c src/output.c \
    src/unit.c src/utils.c
  ./autogen.sh
  configure_std
  make -j"$JOBS"
  install_bin src/bmon bmon
}
