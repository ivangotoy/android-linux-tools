VERSION=1.17.0
URL=https://git.kernel.org/pub/scm/linux/kernel/git/jaegeuk/f2fs-tools.git/snapshot/f2fs-tools-$VERSION.tar.gz
SHA256=1dbc89ada373b43cc9130b47ad3f575117583ca74715e952046c88a121a2a469
CHECKSUM_SOURCE="no release tarballs or checksums upstream; cgit snapshot of tag 1.17.0 (commit 83fd39a184df96db5def895ddc55bf68e720ef76), sha256 pinned at download"
# licences of the compiled sources (COPYING and the file headers): the tools GPL version 2 (fsck/, files without a
# licence line: COPYING); lib/libf2fs*.c, mkfs/f2fs_format*.c and include/f2fs_fs.h dual GPL or LGPL version 2.1;
# lib/nls_utf8.c GPL with no version named; fsck/dict.c the kazlib licence
LICENSE="GPL-2.0-only AND (GPL-2.0-only OR LGPL-2.1-only) AND GPL-1.0-or-later AND Kazlib"
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices fsck/dict.c fsck/dict.h
  ./autogen.sh
  # preadv2() (API 33) is declared at API 35 and used (HAVE_PREADV2)
  configure_std --without-selinux --without-blkid --without-lzo2 --without-lz4
  make -j"$JOBS" -C lib
  make -j"$JOBS" -C fsck LDFLAGS="$LT_LDFLAGS"
  make -j"$JOBS" -C mkfs LDFLAGS="$LT_LDFLAGS"
  make -j"$JOBS" -C tools LDFLAGS="$LT_LDFLAGS"
  install_bin fsck/fsck.f2fs fsck.f2fs
  # same program, mode chosen by argv[0]: shipped once, the other names are hardlinks made at install
  install_link fsck.f2fs dump.f2fs
  install_link fsck.f2fs resize.f2fs
  install_link fsck.f2fs sload.f2fs
  install_bin mkfs/mkfs.f2fs mkfs.f2fs
  install_bin tools/f2fs_io/f2fs_io f2fs_io
}
