VERSION=1.0
URL=https://github.com/stevegrubb/libcap-ng/archive/refs/tags/v$VERSION.tar.gz
TARBALL=libcap-ng-$VERSION.tar.gz
SHA256=c6d1d1bff16023846300bf73b6b06339a1c0753a9c0557500bc3d71e7764f865
CHECKSUM_SOURCE="GitHub tag archive v$VERSION (tag -> commit 442be80d643ba0cb5f8d43b4588621440cc248cd, unsigned; upstream publishes no checksum or signature for 1.0); sha256 equals termux-packages packages/libcap-ng/build.sh, sha512 equals Arch Linux libcap-ng PKGBUILD 1.0-1"
# the library is LGPL-2.1-or-later (COPYING.LIB), the programs pscap, netcap and filecap GPL-2.0-or-later (COPYING)
LICENSE="LGPL-2.1-or-later AND GPL-2.0-or-later"
build() {
  ./autogen.sh
  configure_std --without-python --without-python3 --disable-cap-audit
  make -j"$JOBS" -C src libcap-ng.la
  install_lib -C src install
  # pscap, netcap, filecap (libtool links them: -all-static)
  make -j"$JOBS" -C utils LDFLAGS="$LT_LDFLAGS"
  local p
  for p in pscap netcap filecap; do install_bin "utils/$p" "$p"; done
}
