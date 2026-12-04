VERSION=1.0pre4
URL=https://www.ex-parrot.com/pdw/iftop/download/iftop-$VERSION.tar.gz
SHA256=f733eeea371a7577f8fe353d86dd88d16f5b2a2e702bd96f5ffb2c197d9b4f97
CHECKSUM_SOURCE="no upstream checksum or signature published; sha256 pinned at download (same file as Alpine aports community/iftop)"
LICENSE="GPL-2.0-or-later AND BSD-2-Clause AND BSD-4-Clause-Shortened AND BSD-4-Clause-UC"
DEPS="libpcap ncurses"
# resolves host names (getnameinfo in the resolver thread): link against the system libc for netd DNS
LINKAGE=dynamic
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices ethertype.h extract.h ip.h llc.h ppp.h sll.h tcp.h token.h
  LIBS=-lncursesw configure_std --with-libpcap="$DEPROOT" --with-resolver=netdb
  make -j"$JOBS"
  install_bin iftop iftop
}
