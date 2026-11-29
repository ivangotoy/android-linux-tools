# nethogs: network bandwidth per process (libpcap, /proc/net and /proc/<pid>/fd), ncurses (C++)
VERSION=0.9.0
URL=https://github.com/raboof/nethogs/archive/refs/tags/v$VERSION.tar.gz
TARBALL=nethogs-$VERSION.tar.gz
SHA256=5961bef2155c05695d2fe7e79aa11194981b5afd1cad9bf1f259c7f30d5487c3
CHECKSUM_SOURCE="no upstream checksum or signature published for v$VERSION (commit 2d5e96c5af8edc9dbdfa61ca71464f636a2af291); GitHub tag archive, sha256 pinned at download (same as termux-packages root-packages/nethogs)"
LICENSE=GPL-2.0-or-later
DEPS="libpcap ncurses"
build() {
  # upstream's Makefile build of the program only (MakeApp.mk; `all` also builds a test program); the version
  # comes from git describe or the directory name otherwise, so it is passed
  # the NDK headers declare neither index()/rindex() (removed from POSIX.1-2008) nor the BSD quad_t: mapped to
  # strchr(), strrchr() and int64_t as termux-packages root-packages/nethogs/build.sh does
  make -C src -f MakeApp.mk -j"$JOBS" nethogs VERSION="$VERSION" NCURSES_LIBS=-lncursesw \
    CFLAGS="$CFLAGS" CXXFLAGS="$CXXFLAGS -std=c++14" LDFLAGS="$LDFLAGS" \
    CPPFLAGS="$CPPFLAGS -Dindex=strchr -Drindex=strrchr -Dquad_t=int64_t"
  install_bin src/nethogs nethogs
}
