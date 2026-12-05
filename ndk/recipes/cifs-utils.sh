VERSION=7.9
URL=https://download.samba.org/pub/linux-cifs/cifs-utils/cifs-utils-$VERSION.tar.bz2
SHA256=9f3750f402520b15c2c8eb52fd485df6ea77e5e66fe5e39ce8ac4386c32c0296
CHECKSUM_SOURCE="detached signature $URL.asc, cifs-utils Distribution Verification Key C699981A31F338706C817650DF5BA9D30642D5A0; musl-1.2.5.tar.gz (only its COPYRIGHT is used): no signature checked, sha256 recorded at pin time, its COPYRIGHT equal to the file at tag v1.2.5 of git.musl-libc.org"
# musl release tarball: only its COPYRIGHT (musl-derived code from patch 0001)
EXTRA_SRCS=("https://musl.libc.org/releases/musl-1.2.5.tar.gz a9a118bbe84d8764da0ea0d28b3ab3fae8477fc7e4085d90102b8596fc7c75e4")
LICENSE="GPL-3.0-or-later AND MIT"
DEPS="talloc libcap"
# mount.cifs resolves the server name (getaddrinfo): system libc for netd DNS; talloc/libcap static
LINKAGE=dynamic
build() {
  # android_compat.c (patch 0001) follows musl's addmntent() and getpass(): musl's MIT COPYRIGHT
  tar -xzOf "$DL/musl-1.2.5.tar.gz" musl-1.2.5/COPYRIGHT > LICENSE.musl-COPYRIGHT
  # addmntent()/getpass() for bionic (android_compat.c from the patch); bionic has res_query in libc, no libresolv
  mkdir -p compat
  $CC $CFLAGS $CPPFLAGS -c android_compat.c -o compat/android_compat.o
  $AR rcs compat/libandroidcompat.a compat/android_compat.o
  $AR rcs compat/libresolv.a
  LIBS="-L$PWD/compat -landroidcompat" ac_cv_func_malloc_0_nonnull=yes ac_cv_func_realloc_0_nonnull=yes \
  LDFLAGS="$LDFLAGS -L$PWD/compat" ROOTSBINDIR=/usr/sbin \
    configure_std --disable-cifsupcall --disable-cifscreds --disable-cifsidmap --disable-cifsacl \
    --disable-smbinfo --disable-pythontools --disable-pam --disable-systemd --disable-man --with-libcap=yes
  make -j"$JOBS" mount.cifs
  install_bin mount.cifs mount.cifs
}
