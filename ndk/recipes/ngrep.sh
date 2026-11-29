# ngrep: grep over network packets (libpcap); match expressions with PCRE2 (no JIT in the pcre2 recipe)
VERSION=1.49.0
URL=https://github.com/jpr5/ngrep/archive/refs/tags/v$VERSION.tar.gz
TARBALL=ngrep-$VERSION.tar.gz
SHA256=6c94b31681316b7469a3ace92d2aeec7c9f490bd6782453dff2ade0e289a3348
CHECKSUM_SOURCE="no upstream checksum or signature published (tag v$VERSION, tag object dacbdf14ae09c649e506b678a9dd7cc61aa4ff45 -> commit 7a2204f6f62f1b85d72ac197900419593c1cea86, unsigned); GitHub tag archive, sha256 pinned at download (same file as Alpine aports main/ngrep, sha512, and buildroot package/ngrep, sha256)"
LICENSE=LicenseRef-ngrep
DEPS="libpcap pcre2"
# BPF filter expressions with host names (pcap_compile -> getaddrinfo): link against the system libc for netd DNS
LINKAGE=dynamic
build() {
  # --enable-pcre2: the bundled GNU regex 0.12 is GPL-2.0-or-later, which ngrep's licence (advertising clause) cannot
  # be combined with. configure reads the flags from pcre2-config: the static libraries of the pcre2 recipe.
  mkdir -p alt-bin
  printf '%s\n' '#!/bin/sh' 'case "$1" in' "  --cflags-posix) echo '-I$DEPROOT/include' ;;" \
    "  --libs-posix) echo '-L$DEPROOT/lib -lpcre2-posix -lpcre2-8' ;;" '  *) exit 1 ;;' 'esac' > alt-bin/pcre2-config
  chmod 755 alt-bin/pcre2-config
  # the Docker container name lookup (-r) talks to the Docker socket, which Android does not have
  NGREP_PCRE2_CONFIG_SCRIPT="$PWD/alt-bin/pcre2-config" configure_std --enable-pcre2 --enable-ipv6 \
    --disable-container-resolution --with-pcap-includes="$DEPROOT/include"
  make -j"$JOBS"
  install_bin ngrep ngrep
}
