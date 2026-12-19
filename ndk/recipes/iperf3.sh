VERSION=3.22.2
URL=https://downloads.es.net/pub/iperf/iperf-$VERSION.tar.gz
SHA256=b9c1cc6c7e16152e0fff7921bd3a88d9d242c4670edf4df6ef815e89d9b260a4
CHECKSUM_SOURCE="$URL.sha256 published by ESnet"
LICENSE="BSD-3-Clause-LBNL AND BSD-2-Clause"
SRCDIR=iperf-$VERSION
# resolves host names (getaddrinfo/gethostbyname2/getnameinfo): link against the system libc for netd DNS
LINKAGE=dynamic
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices src/dscp.c src/iperf_util.c
  configure_std --without-openssl --without-sctp
  make -j"$JOBS" LDFLAGS="$LT_LDFLAGS"
  install_bin src/iperf3 iperf3
}
