# popt: command-line option parser (static) for sgdisk
VERSION=1.19
URL=https://ftp.osuosl.org/pub/rpm/popt/releases/popt-1.x/popt-$VERSION.tar.gz
SHA256=c25a4838fc8e4c1c8aacb8bd620edb3084a3d63bf8987fdad3ca2758c63240f9
CHECKSUM_SOURCE="no detached signature or checksum published next to the tarball; OSUOSL mirror of ftp.rpm.org (whose HTTPS certificate does not name it), sha256 pinned at download (same file as Alpine aports main/popt, sha512, termux-packages packages/libpopt and buildroot package/popt, sha256)"
LICENSE=MIT
build() {
  configure_std
  make -j"$JOBS" -C src
  install_lib -C src install
}
