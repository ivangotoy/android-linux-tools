VERSION=1.11.1
URL=https://github.com/lz4/lz4/releases/download/v$VERSION/lz4-$VERSION.tar.gz
SHA256=683fed08a844ad012196381e40badf80c0bbe4962959761416d41c9e67d77ec7
CHECKSUM_SOURCE="$URL.sha256 published in the GitHub release"
LICENSE="BSD-2-Clause AND GPL-2.0-or-later"
build() {
  # licence texts (the top-level LICENSE only points to them): lib/ (BSD-2-Clause), programs/ (GPL-2.0)
  cp lib/LICENSE LICENSE.lib-LICENSE
  cp programs/COPYING LICENSE.programs-COPYING
  make -j"$JOBS" -C programs lz4 CC="$CC" AR="$AR" CFLAGS="$CFLAGS" LDFLAGS="$LDFLAGS"
  install_bin programs/lz4 lz4
  # liblz4.a + headers + liblz4.pc for dependants (erofs-utils, squashfs-tools)
  make -j"$JOBS" -C lib liblz4.a CC="$CC" AR="$AR" CFLAGS="$CFLAGS"
  install_lib -C lib install PREFIX=/usr BUILD_SHARED=no CC="$CC" AR="$AR" CFLAGS="$CFLAGS"
}
