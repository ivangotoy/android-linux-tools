VERSION=0.97
URL=https://github.com/traviscross/mtr/archive/refs/tags/v$VERSION.tar.gz
TARBALL=mtr-$VERSION.tar.gz
SHA256=ac613e53c982300f3c6c1111be0e07e27271a7fec8a15d37f1c32a7a8c365d75
CHECKSUM_SOURCE="GitHub tag archive v$VERSION (the bitwizard.nl release tarball is known to lack utils.h); no upstream signature"
LICENSE="GPL-2.0-only AND BSD-3-Clause"
# libcap: mtr-packet drops its capabilities after opening the raw sockets
DEPS="ncurses libcap"
# resolves host names (getaddrinfo/gethostbyname2/getnameinfo): link against the system libc for netd DNS
LINKAGE=dynamic
build() {
  # the BSD notice of portability/queue.h: BSDCOPYING, a top-level file whose name ndk/build.sh does not collect
  cp BSDCOPYING LICENSE.BSDCOPYING
  echo "$VERSION" > .tarball-version
  ./bootstrap.sh
  # 0.97's braille graphs (configure finds libncursesw: HAVE_CURSESW, ui/display.h WITH_BRAILLE_DISPLAY) call
  # addwstr, which curses.h declares only with NCURSES_WIDECHAR; bionic defines no _XOPEN_SOURCE that would set it
  export CPPFLAGS="$CPPFLAGS -DNCURSES_WIDECHAR=1"
  configure_std --without-gtk --without-jansson --with-ncurses
  make -j"$JOBS"
  # mtr-packet does no name resolution: relink it fully static
  rm -f mtr-packet
  make mtr-packet LDFLAGS="$LDFLAGS_BASE -static"
  install_bin mtr mtr
  install_bin mtr-packet mtr-packet
}
