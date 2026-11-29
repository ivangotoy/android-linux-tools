# libconfuse: configuration file parser (static) for bmon
VERSION=3.4
URL=https://github.com/libconfuse/libconfuse/releases/download/v$VERSION/confuse-$VERSION.tar.xz
SHA256=36bfa3928f9c323914c7c8317e8722cb22f41db69d7c9d4c24b4689fa955445d
CHECKSUM_SOURCE="release asset of tag v$VERSION (tag object 2ebe92e71cea3cc614d493650dd0fa60e562b2f1 with a GitHub-verified signature -> commit 45b0d08f83190ed20511cfd612e195e6e2d17377; the signature does not cover the asset); no checksum published for 3.4; sha256 pinned at download (same file as Alpine aports main/confuse, sha512, and buildroot package/libconfuse, sha256)"
LICENSE=ISC
SRCDIR=confuse-$VERSION
build() {
  configure_std --disable-examples
  make -j"$JOBS" -C src
  install_lib -C src install
  # libconfuse.pc (top-level Makefile): bmon finds the library with pkg-config
  install_lib install-pkgconfigDATA
}
