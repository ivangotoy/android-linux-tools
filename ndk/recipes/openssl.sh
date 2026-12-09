# libcrypto/libssl (static) for BIND (dig, host) and nmap, and the openssl CLI; curl keeps mbedTLS
VERSION=3.5.10
URL=https://github.com/openssl/openssl/releases/download/openssl-$VERSION/openssl-$VERSION.tar.gz
SHA256=809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03
CHECKSUM_SOURCE="detached signature $URL.asc, OpenSSL key C46ED3F2CBEFDA1FDAADA44264ED7B1DCCE71CB2; also $URL.sha256"
LICENSE="Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause"
# the openssl CLI resolves host names (s_client, s_time): link against the system libc for netd DNS
LINKAGE=dynamic
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices crypto/LPdir_unix.c crypto/seed/seed.c crypto/seed/seed_local.h \
    crypto/x509/v3_pci.c crypto/x509/v3_pcia.c include/internal/o_dir.h include/openssl/seed.h
  # OPENSSLDIR: default CA file is <dir>/cert.pem = the module's Mozilla bundle (dig +tls verification,
  # openssl s_client) and default config <dir>/openssl.cnf (shipped by the module)
  env -u CFLAGS -u CXXFLAGS -u LDFLAGS ANDROID_NDK_ROOT=/opt/ndk PATH="$TC/bin:$PATH" CC=clang \
    ./Configure android-arm64 -D__ANDROID_API__=$API --prefix=/usr --libdir=lib \
    --openssldir=/system/etc/android-linux-tools/etc/ssl \
    no-shared no-module no-engine no-dso no-tests no-docs no-ssl3 no-comp \
    $CFLAGS -Wl,--gc-sections -Wl,--build-id=sha1
  # crypto/buildinf.h would embed the full compiler command line (including the build paths of
  # -ffile-prefix-map); generate it with a fixed description instead
  make crypto/buildinf.h
  perl util/mkbuildinf.pl "clang (Android NDK, aarch64-linux-android$API)" android-arm64 > crypto/buildinf.h
  make -j"$JOBS" build_libs
  make -j"$JOBS" build_programs
  install_bin apps/openssl openssl
  install_lib install_dev
  rm -rf "$PKGDIR/lib/cmake"
}
