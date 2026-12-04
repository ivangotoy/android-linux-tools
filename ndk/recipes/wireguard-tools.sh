VERSION=1.0.20260223
URL=https://git.zx2c4.com/wireguard-tools/snapshot/wireguard-tools-$VERSION.tar.xz
SHA256=af459827b80bfd31b83b08077f4b5843acb7d18ad9a33a2ef532d3090f291fbf
SPDX_COMMIT=31ba1a50e5397e00a304dbadc76531740e89ee48
EXTRA_SRCS=("https://raw.githubusercontent.com/spdx/license-list-data/$SPDX_COMMIT/text/MIT.txt b05785f9f18e6716bab63424b11454513b9943a222595b70411009202fc592b5")
CHECKSUM_SOURCE="cgit signed snapshot ${URL%.xz}.asc (signature over the uncompressed tar), Jason A. Donenfeld key AB9942E6D4A4CFC3412620A749FC7012A5DE03AE; MIT.txt: no upstream checksum, SPDX license-list-data tag v3.29.0 (commit $SPDX_COMMIT), sha256 recorded at pin time"
LICENSE="GPL-2.0-only AND MIT"
# resolves host names (getaddrinfo/gethostbyname2/getnameinfo): link against the system libc for netd DNS
LINKAGE=dynamic
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices src/ipc-linux.h src/ipc-uapi-unix.h src/ipc-uapi.h
  # the MIT text those headers name (the tree has none)
  install -m 0644 "$DL/MIT.txt" LICENSE.MIT.txt
  make -j"$JOBS" -C src wg PLATFORM=linux
  install_bin src/wg wg
  # wg-quick: upstream's Android variant (src/wg-quick/android.c), as wireguard-android and Termux build it
  $CC $CFLAGS $CPPFLAGS -std=gnu11 -D_GNU_SOURCE -o src/wg-quick-android src/wg-quick/android.c $LDFLAGS -ldl
  install_bin src/wg-quick-android wg-quick
}
