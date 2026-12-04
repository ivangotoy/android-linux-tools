VERSION=1.47.4
URL=https://www.kernel.org/pub/linux/kernel/people/tytso/e2fsprogs/v$VERSION/e2fsprogs-$VERSION.tar.xz
SHA256=fd5bf388cbdbe006a3d3b318d983b2948382440acc85a87f1e7d108653e8db0b
CHECKSUM_SOURCE="kernel.org sha256sums.asc in the same directory (kernel.org checksum autosigner B8868C80BA62A1FFFAF5FDA9632D3A06589DA6B1)"
LICENSE="GPL-2.0-or-later AND LGPL-2.0-or-later AND BSD-3-Clause AND MIT AND Kazlib"
build() {
  # licence texts of linked code that are not top-level files of the source (ndk/build.sh collects only those): the private libuuid (NOTICE points to it)
  cp lib/uuid/COPYING LICENSE.uuid-COPYING
  # the MIT-style notices of lib/ss and lib/et (NOTICE points to the source headers), lib/et/com_right.c (BSD-3-Clause,
  # from Kerberos4kth), lib/support/profile.c (MIT Kerberos) and lib/support/dict.c and dict.h (Kazlib)
  alt_source_notices LICENSE.source-notices lib/ss/mit-sipb-copyright.h lib/et/com_err.c lib/et/com_right.c \
    lib/support/profile.c lib/support/dict.c lib/support/dict.h
  # qsort_r() is API 36 (in libc.a, not declared at API 35): CONFIG_SITE says no, kept explicit here; backtrace()
  # (API 33) is declared at API 35 and turned off by --disable-backtrace and ac_cv_func_backtrace=no
  configure_std --disable-fuse2fs --disable-uuidd --disable-fsck --disable-defrag --disable-e2initrd-helper \
    --disable-backtrace --without-libarchive --disable-tdb ac_cv_func_qsort_r=no ac_cv_func_backtrace=no
  make -j"$JOBS" libs
  make -j"$JOBS" -C e2fsck e2fsck
  make -j"$JOBS" -C misc mke2fs tune2fs dumpe2fs e2image filefrag
  make -j"$JOBS" -C debugfs debugfs
  make -j"$JOBS" -C resize resize2fs
  install_bin e2fsck/e2fsck e2fsck
  install_bin misc/mke2fs mke2fs
  install_bin misc/tune2fs tune2fs
  install_bin resize/resize2fs resize2fs
  install_bin debugfs/debugfs debugfs
  local p
  for p in dumpe2fs e2image filefrag; do install_bin "misc/$p" "$p"; done
}
