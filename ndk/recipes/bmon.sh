# bmon: bandwidth monitor and rate estimator (netlink statistics through libnl-route), ncurses
VERSION=5.0
URL=https://github.com/tgraf/bmon/archive/refs/tags/v$VERSION.tar.gz
TARBALL=bmon-$VERSION.tar.gz
SHA256=cd7f5fb366a8c32c0e33c79a5daae78edd273993d0edf1036638f269400cf012
CHECKSUM_SOURCE="no upstream checksum or signature published for v$VERSION (commit f713731c1a5df48a64cfb361ad6ed5fd059c0a54); GitHub tag archive, sha256 pinned at download (same as termux-packages packages/bmon)"
LICENSE="BSD-2-Clause AND MIT"
DEPS="libconfuse libnl ncurses"
build() {
  ./autogen.sh
  configure_std
  make -j"$JOBS"
  install_bin src/bmon bmon
}
