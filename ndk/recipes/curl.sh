VERSION=8.24.0
URL=https://curl.se/download/curl-$VERSION.tar.xz
SHA256=fc2186817a3966cc99567da5d7284bcd5ed0538d654a634f666ebeeeebe4b174
CHECKSUM_SOURCE="detached signature $URL.asc, Daniel Stenberg key 27EDEAF22F3ABCEB50DB9A125CC908FDB71E12C2"
LICENSE="curl AND ISC"
DEPS="mbedtls cacert"
# resolves host names (getaddrinfo/gethostbyname2/getnameinfo): link against the system libc for netd DNS
LINKAGE=dynamic
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices lib/curlx/inet_ntop.c lib/curlx/inet_pton.c
  configure_std --with-mbedtls="$DEPROOT" --with-zlib --without-libpsl --without-libidn2 --without-nghttp2 \
    --without-brotli --without-zstd --without-libssh2 --disable-ldap --disable-ldaps \
    --enable-threaded-resolver --disable-ares --disable-manual --disable-docs \
    --with-ca-bundle=/system/etc/android-linux-tools/etc/ssl/cert.pem \
    --without-ca-path --without-ca-fallback
  make -j"$JOBS" LDFLAGS="$LT_LDFLAGS"
  install_bin src/curl curl
  # libcurl (static library, headers, curl-config) for git's https transport
  install_lib install
}
