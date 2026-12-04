VERSION=7.3.0
URL=https://mirrors.edge.kernel.org/pub/linux/utils/net/iproute2/iproute2-$VERSION.tar.xz
SHA256=5c1789d290bba048a6135ed1ab81b0402dd0fb528d1f1421765c42b1fc3d6289
SPDX_COMMIT=31ba1a50e5397e00a304dbadc76531740e89ee48
EXTRA_SRCS=("https://raw.githubusercontent.com/spdx/license-list-data/$SPDX_COMMIT/text/MIT.txt b05785f9f18e6716bab63424b11454513b9943a222595b70411009202fc592b5")
CHECKSUM_SOURCE="kernel.org ${URL%.xz}.sign (Stephen Hemminger key 110B8614708F62B83DD19F23F028172EC6AEB2B3, over the uncompressed tar) and sha256sums.asc (kernel.org checksum autosigner B8868C80BA62A1FFFAF5FDA9632D3A06589DA6B1); MIT.txt: no upstream checksum, SPDX license-list-data tag v3.29.0 (commit $SPDX_COMMIT), sha256 recorded at pin time"
LICENSE="GPL-2.0-or-later AND MIT"
DEPS="libmnl"
# resolves host names (getaddrinfo/gethostbyname2/getnameinfo): link against the system libc for netd DNS
LINKAGE=dynamic
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices include/uapi/linux/batman_adv.h
  # the MIT text those headers name (the tree has none)
  install -m 0644 "$DL/MIT.txt" LICENSE.MIT.txt
  ./configure --prefix=/usr --libbpf_force off --color auto
  sed -i -e '/^HAVE_ELF/d' -e '/^HAVE_SELINUX/d' -e '/^HAVE_CAP/d' -e '/^HAVE_BERKELEY_DB/d' -e '/^HAVE_TIRPC/d' config.mk
  # SHARED_LIBS=n links link types, qdiscs, filters and actions into ip/tc instead of loading them with
  # dlopen() from shared objects, which the module does not ship
  make -j"$JOBS" SUBDIRS="lib ip tc misc bridge genl devlink" SHARED_LIBS=n CC="$CC" AR="$AR" \
    CCOPTS="$CFLAGS" LDFLAGS="$LDFLAGS" V=1
  install_bin ip/ip ip
  install_bin tc/tc tc
  install_bin misc/ss ss
  install_bin bridge/bridge bridge
  install_bin ip/rtmon rtmon
  install_bin genl/genl genl
  install_bin devlink/devlink devlink
  local p
  for p in nstat ifstat lnstat; do install_bin "misc/$p" "$p"; done
}
