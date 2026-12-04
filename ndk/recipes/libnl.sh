# libnl-3 with libnl-genl-3 and libnl-route-3 (static): for iw, nfs-utils (genl) and bmon (route)
VERSION=3.12.0
URL=https://github.com/thom311/libnl/releases/download/libnl${VERSION//./_}/libnl-$VERSION.tar.gz
SHA256=fc51ca7196f1a3f5fdf6ffd3864b50f4f9c02333be28be4eeca057e103c0dd18
CHECKSUM_SOURCE="detached signature $URL.sig, Thomas Haller key 67DA3FAEBAE276BA58FC6CE314F18A98993AECD5 (expired 2025), and $URL.sha256sum of the GitHub release"
LICENSE="LGPL-2.1-only AND BSD-3-Clause"
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices include/netlink/xfrm/ae.h include/netlink/xfrm/lifetime.h \
    include/netlink/xfrm/sa.h include/netlink/xfrm/selector.h include/netlink/xfrm/sp.h \
    include/netlink/xfrm/template.h lib/xfrm/ae.c lib/xfrm/sa.c lib/xfrm/sp.c
  # with the patched private linux/socket.h, bionic's struct sockaddr_storage provides the kernel's
  # __kernel_sockaddr_storage (as termux-packages packages/libnl/build.sh does)
  export CFLAGS="$CFLAGS -Dsockaddr_storage=__kernel_sockaddr_storage"
  configure_std --disable-cli --disable-debug --disable-pthreads
  make -j"$JOBS"
  install_lib
}
