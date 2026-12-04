VERSION=1.5.7
URL=https://github.com/facebook/zstd/releases/download/v$VERSION/zstd-$VERSION.tar.gz
SHA256=eb33e51f49a15e023950cd7825ca74a4a2b43db8354825ac24fc1b7ee09e6fa3
CHECKSUM_SOURCE="$URL.sha256 and detached signature $URL.sig (key 4EF4AC63455FC9F4545D9B7DEF8FE99528B52FFD)"
LICENSE="(BSD-3-Clause OR GPL-2.0-only) AND MIT"
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices lib/common/threading.h lib/common/xxhash.c lib/common/xxhash.h \
    lib/dictBuilder/divsufsort.c lib/dictBuilder/divsufsort.h
  make -j"$JOBS" -C programs zstd CC="$CC" AR="$AR" MOREFLAGS="$CFLAGS" LDFLAGS="$LDFLAGS" \
    HAVE_ZLIB=0 HAVE_LZMA=0 HAVE_LZ4=0 HAVE_THREAD=1 ZSTD_LEGACY_SUPPORT=0 BACKTRACE=0
  install_bin programs/zstd zstd
  # libzstd.a + headers + libzstd.pc for dependants (erofs-utils, squashfs-tools)
  make -j"$JOBS" -C lib libzstd.a CC="$CC" AR="$AR" MOREFLAGS="$CFLAGS" ZSTD_LEGACY_SUPPORT=0
  install_lib -C lib install-static install-includes install-pc PREFIX=/usr CC="$CC" AR="$AR" MOREFLAGS="$CFLAGS" \
    ZSTD_LEGACY_SUPPORT=0
}
