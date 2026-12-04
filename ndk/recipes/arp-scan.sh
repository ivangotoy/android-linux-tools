# arp-scan: ARP host discovery. Its IEEE OUI list (ieee-oui.txt) and local vendor file
# (mac-vendor.txt) of the release tarball are shipped in $ALTDIR/share/arp-scan, the compiled-in default of both.
VERSION=1.10.0
URL=https://github.com/royhills/arp-scan/releases/download/$VERSION/arp-scan-$VERSION.tar.gz
SHA256=a078fe8711ecbb8b99121c3d8be26ae7e7f339f11010ef61318be4f33394d012
CHECKSUM_SOURCE="no upstream checksum or signature published; release asset of tag $VERSION (commit 0e6fd36122d50128fffd6f82ca1153f224f8fcd5), sha256 pinned at download (same file as Alpine aports community/arp-scan, sha512, and buildroot package/arp-scan, sha256)"
LICENSE="GPL-3.0-or-later AND BSD-3-Clause"
# libcap: arp-scan keeps only CAP_NET_RAW of the permitted set and enables it only while it opens the capture
DEPS="libpcap libcap"
# resolves target host names (getaddrinfo) unless --numeric: link against the system libc for netd DNS
LINKAGE=dynamic
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices mt19937ar.c mt19937ar.h
  # ieee-oui.txt is read from <datadir>/arp-scan, mac-vendor.txt from <sysconfdir>/arp-scan: both
  # $ALTDIR/share/arp-scan. get-oui (downloads the list from the IEEE) and arp-fingerprint (Perl) are not shipped.
  configure_std --datadir=/system/etc/android-linux-tools/share --sysconfdir=/system/etc/android-linux-tools/share \
    --with-libcap=yes
  make -j"$JOBS" arp-scan
  install_bin arp-scan arp-scan
  local d="$OUT/data/rt/arp-scan/share/arp-scan"
  rm -rf "$d"
  mkdir -p "$d"
  cp ieee-oui.txt mac-vendor.txt "$d/"
}
