VERSION=2.42.4
URL=https://www.kernel.org/pub/linux/utils/util-linux/v2.42/util-linux-$VERSION.tar.xz
SHA256=fbd62a100ab7bb8746ba0661255c3c48185b1e9021507c624da01fbc696330ec
CHECKSUM_SOURCE="kernel.org sha256sums.asc in the same directory (kernel.org checksum autosigner B8868C80BA62A1FFFAF5FDA9632D3A06589DA6B1); musl-1.2.5.tar.gz (only its COPYRIGHT is used): no signature checked, sha256 recorded at pin time, its COPYRIGHT equal to the file at tag v1.2.5 of git.musl-libc.org"
# musl release tarball: only its COPYRIGHT (musl-derived code from patch 0001)
EXTRA_SRCS=("https://musl.libc.org/releases/musl-1.2.5.tar.gz a9a118bbe84d8764da0ea0d28b3ab3fae8477fc7e4085d90102b8596fc7c75e4")
# licences of the compiled sources (SPDX lines and licence headers of the files built; README.licensing): most
# programs GPL-2.0-or-later; nsenter, lscpu-dmi, chrt, taskset and ionice GPL-2.0-only; fallocate, zramctl and
# lib/ismounted.c GPL-1.0-or-later (no version named); hexdump and script BSD-4-Clause-UC; rfkill ISC; libblkid,
# libmount, libsmartcols and parts of lib/ LGPL-2.1-or-later; libuuid and lib/logindefs.c BSD-3-Clause;
# lib/xxhash.c BSD-2-Clause; lib/crc64.c MIT; libsmartcols' bison parser GPL-3.0-or-later WITH Bison-exception-2.2;
# the lib/ files that say so public domain; files without a licence line GPL-2.0-or-later (COPYING)
LICENSE="GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain"
DEPS="libcap-ng"
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices include/logindefs.h include/xxhash.h lib/crc64.c lib/logindefs.c \
    lib/xxhash.c libuuid/src/gen_uuid.c libuuid/src/pack.c libuuid/src/unpack.c \
    libuuid/src/uuid.h libuuid/src/uuidP.h libuuid/src/uuidd.h sys-utils/rfkill.c term-utils/script.c
  # no --disable-all-programs: findmnt has no --enable switch and would stay disabled; only the
  # programs below (and the libraries they need) are built by make
  # script needs openpty(): configure looks for it in libutil only; bionic has it in libc: an empty libutil.a
  mkdir -p compat
  $AR rc compat/libutil.a
  export LDFLAGS="$LDFLAGS -L$PWD/compat"
  LT_LDFLAGS="$LT_LDFLAGS -L$PWD/compat"
  # bionic has no <sys/fanotify.h> (no fanotify_init/fanotify_mark wrappers): disable libmount's fanotify monitor
  ac_cv_type_struct_fanotify_event_info_header=no configure_std \
    --without-python --without-systemd --without-udev --without-ncursesw --without-ncurses --without-tinfo \
    --without-readline --without-libmagic --without-selinux --without-audit --without-cryptsetup \
    --without-btrfs --without-econf --disable-makeinstall-chown --disable-makeinstall-setuid \
    --disable-liblastlog2 --disable-pam-lastlog2 --with-cap-ng
  local p progs="setpriv lsblk blkid findmnt lscpu nsenter unshare lsns losetup dmesg wipefs fallocate zramctl taskset chrt ionice prlimit rfkill hexdump script"
  make -j"$JOBS" $progs LDFLAGS="$LT_LDFLAGS"
  for p in $progs; do install_bin "$p" "$p"; done
  # libuuid (header and static library) for nfs-utils
  make -j"$JOBS" libuuid.la
  mkdir -p "$PKGDIR/include/uuid" "$PKGDIR/lib"
  cp libuuid/src/uuid.h "$PKGDIR/include/uuid/"
  cp .libs/libuuid.a "$PKGDIR/lib/"
  # libblkid (header, static library, pkg-config file) for exfatprogs' mkfs.exfat; built above for blkid
  make -j"$JOBS" libblkid.la libblkid/blkid.pc
  mkdir -p "$PKGDIR/include/blkid" "$PKGDIR/lib/pkgconfig"
  cp libblkid/src/blkid.h "$PKGDIR/include/blkid/"
  cp .libs/libblkid.a "$PKGDIR/lib/"
  # paths relative to prefix= (build.sh rewrites prefix= to the private sysroot of the dependant)
  sed -e 's|^exec_prefix=.*|exec_prefix=${prefix}|' -e 's|^libdir=.*|libdir=${exec_prefix}/lib|' \
      -e 's|^includedir=.*|includedir=${prefix}/include|' libblkid/blkid.pc > "$PKGDIR/lib/pkgconfig/blkid.pc"
  # licence texts besides COPYING (GPL-2.0-or-later, read by build.sh): the ones of LICENSE above, from
  # Documentation/licenses/
  local l
  for l in GPL-2.0-only LGPL-2.1-or-later BSD-4-Clause-UC BSD-3-Clause BSD-2-Clause ISC MIT GPL-3.0-or-later; do
    cp "Documentation/licenses/COPYING.$l" "LICENSE.$l"
  done
  # libmount's strverscmp() (patch 0001) comes from musl: musl's MIT COPYRIGHT with its holder line
  tar -xzOf "$DL/musl-1.2.5.tar.gz" musl-1.2.5/COPYRIGHT > LICENSE.musl-COPYRIGHT
}
