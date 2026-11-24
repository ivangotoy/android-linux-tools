# libtraceevent (library for perf and trace-cmd): parses the kernel's trace event formats. Static library only; the
# event plugins (shared objects that libtraceevent loads with dlopen()) are not built.
VERSION=1.9.1
URL=https://git.kernel.org/pub/scm/libs/libtrace/libtraceevent.git/snapshot/libtraceevent-$VERSION.tar.gz
SHA256=3bc19dd940914260ba591b5276723bf84bb43f82c7c3d4267622bee4d016ea55
CHECKSUM_SOURCE="git.kernel.org snapshot of the signed tag libtraceevent-$VERSION (tag object 888c0e1e01f3e1d0c11802c972299fb0a665d0dc, commit 34ee98e346e6c8f6586fa3a67db5ba2380403bc3; Steven Rostedt key 5ED9A48FC54C0A22D1D0804CEBC26CDB5A56DE73, signing subkey 514B0EDE3C387F944FB3799329E574109AEBFAAA, from kernel.org pgpkeys.git); its files equal git archive of the tag; sha256 recorded at pin time"
LICENSE="LGPL-2.1-only AND GPL-2.0-only"
build() {
  # libdir_relative: the Makefile picks lib64 on an LP64 target; prefix /usr is rewritten to the sysroot of each
  # dependant by build.sh (pkg-config file)
  local mk=(CC="$CC" AR="$AR" EXTRA_CFLAGS="$CFLAGS $CPPFLAGS" prefix=/usr libdir_relative=lib V=1)
  make -j"$JOBS" "${mk[@]}" libtraceevent.a
  make "${mk[@]}" "$PWD/libtraceevent.pc"
  mkdir -p "$PKGDIR/lib/pkgconfig" "$PKGDIR/include/traceevent"
  cp lib/libtraceevent.a "$PKGDIR/lib/"
  cp include/traceevent/event-parse.h include/traceevent/event-utils.h include/traceevent/trace-seq.h \
    include/traceevent/kbuffer.h "$PKGDIR/include/traceevent/"
  cp libtraceevent.pc "$PKGDIR/lib/pkgconfig/"
  # the licence texts are in LICENSES/ only (LGPL-2.1 for the library, GPL-2.0 for the kernel-derived headers)
  cp LICENSES/LGPL-2.1 LICENSE.LGPL-2.1
  cp LICENSES/GPL-2.0 LICENSE.GPL-2.0
}
