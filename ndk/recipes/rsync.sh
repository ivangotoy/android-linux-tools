VERSION=3.5.2
URL=https://download.samba.org/pub/rsync/src/rsync-$VERSION.tar.gz
SHA256=a10d591825251e070f74c98df3daad195def4ed81b4a2de16169026aea33f6c8
CHECKSUM_SOURCE="detached signature $URL.asc, key 8EDF88F4731A1E8B45D67FBE6909546B2C52EC2D"
LICENSE="GPL-3.0-or-later AND MIT AND PostgreSQL AND Zlib"
# resolves host names (rsync:// and daemon mode use getaddrinfo): link against the system libc for netd DNS
LINKAGE=dynamic
# zstd and lz4 compression (-z with --compress-choice=zstd/lz4): libzstd.a and liblz4.a of those recipes
DEPS="zstd lz4"
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices lib/addrinfo.h
  # licence texts of linked code that are not top-level files of the source (ndk/build.sh collects only those): the bundled popt
  cp popt/COPYING LICENSE.popt-COPYING
  # configure stops when zstd or lz4 is missing; --enable-xattr-support (-X) takes its branch for *linux* hosts
  configure_std --disable-openssl --disable-xxhash --enable-zstd --enable-lz4 --disable-md2man \
    --disable-iconv --disable-acl-support --enable-xattr-support --with-included-popt --with-included-zlib \
    --disable-idn --with-rsh=ssh
  make -j"$JOBS" rsync
  install_bin rsync rsync
}
