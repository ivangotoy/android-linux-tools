# libtracefs (library for trace-cmd): access to the tracefs/ftrace file system. Static library only.
VERSION=1.8.4
URL=https://git.kernel.org/pub/scm/libs/libtrace/libtracefs.git/snapshot/libtracefs-$VERSION.tar.gz
SHA256=75187bad93e622c94c4a691173e45f08948d38b9a28e9b855b54a3e956d289a6
CHECKSUM_SOURCE="git.kernel.org snapshot of the signed tag libtracefs-$VERSION (tag object 067f9a81520dd98361fc762b36e204babbf0a443, commit 85030efcf90a775f07453d7eab835681c0ad7187; Steven Rostedt key 5ED9A48FC54C0A22D1D0804CEBC26CDB5A56DE73, signing subkey 514B0EDE3C387F944FB3799329E574109AEBFAAA, from kernel.org pgpkeys.git); its files equal git archive of the tag; sha256 recorded at pin time"
LICENSE="LGPL-2.1-only"
DEPS="libtraceevent"
build() {
  # libdir_relative: the Makefile picks lib64 on an LP64 target; prefix /usr is rewritten to the sysroot of each
  # dependant by build.sh (pkg-config file)
  local mk=(CC="$CC" AR="$AR" EXTRA_CFLAGS="$CFLAGS $CPPFLAGS" prefix=/usr libdir_relative=lib V=1)
  make -j"$JOBS" "${mk[@]}" libtracefs.a
  make "${mk[@]}" "$PWD/libtracefs.pc"
  mkdir -p "$PKGDIR/lib/pkgconfig" "$PKGDIR/include/tracefs"
  cp lib/libtracefs.a "$PKGDIR/lib/"
  cp include/tracefs.h "$PKGDIR/include/tracefs/"
  cp libtracefs.pc "$PKGDIR/lib/pkgconfig/"
  # the licence texts are in LICENSES/ only (the library is LGPL-2.1)
  cp LICENSES/LGPL-2.1 LICENSE.LGPL-2.1
}
