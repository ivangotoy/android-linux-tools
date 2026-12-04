VERSION=3.1.20260812
URL=https://github.com/amnezia-vpn/amneziawg-tools/archive/refs/tags/v$VERSION.tar.gz
TARBALL=amneziawg-tools-v$VERSION.tar.gz
SHA256=dbd8ce0748d835d18f30bb76720246b7bfc80bd09cd17c379b1c59f683a18493
SPDX_COMMIT=31ba1a50e5397e00a304dbadc76531740e89ee48
EXTRA_SRCS=("https://raw.githubusercontent.com/spdx/license-list-data/$SPDX_COMMIT/text/MIT.txt b05785f9f18e6716bab63424b11454513b9943a222595b70411009202fc592b5")
CHECKSUM_SOURCE="no signed tarball or checksum upstream; GitHub tag archive of v$VERSION (commit ee0f0a9aa34ff0a0da4b3433b9512781cfe02843), sha256 recorded at pin time; MIT.txt: no upstream checksum, SPDX license-list-data tag v3.29.0 (commit $SPDX_COMMIT), sha256 recorded at pin time"
LICENSE="GPL-2.0-only AND MIT"
# awg resolves endpoint host names (getaddrinfo); awg-quick dlopen()s libbinder_ndk.so for the DNS resolver
LINKAGE=dynamic
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices src/ipc-linux.h src/ipc-uapi-unix.h src/ipc-uapi.h
  # the MIT text those headers name (the tree has none)
  install -m 0644 "$DL/MIT.txt" LICENSE.MIT.txt
  make -j"$JOBS" -C src wg PLATFORM=linux
  install_bin src/wg awg
  # awg-quick: upstream's Android variant (src/wg-quick/android.c, a "shell script written in C" that drives
  # ip/iptables/ndc and the netd DnsResolver over binder), built like wireguard-android/Termux build wg-quick
  $CC $CFLAGS $CPPFLAGS -std=gnu11 -D_GNU_SOURCE -o src/awg-quick src/wg-quick/android.c $LDFLAGS -ldl
  install_bin src/awg-quick awg-quick
}
