VERSION=7.3
URL=https://github.com/strace/strace/releases/download/v$VERSION/strace-$VERSION.tar.xz
SHA256=529634c40910895a9a1f3c5c1e65da2ca9ed72fb158dfc4bcc89efdf05e39b72
CHECKSUM_SOURCE="detached signature $URL.asc, Dmitry V. Levin key FB3DCD19FF874735E4F61CE64E9FE8522F160EC2"
LICENSE="LGPL-2.1-or-later AND BSD-2-Clause AND ISC"
# libdw (elfutils): stack traces of -k/--stack-trace
DEPS="elfutils"
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices bundled/linux/include/uapi/linux/nfc.h \
    bundled/linux/include/uapi/linux/nl80211.h bundled/linux/include/uapi/linux/tee.h
  # the LGPL text (COPYING points to this file, whose name ndk/build.sh does not collect)
  cp LGPL-2.1-or-later LICENSE.LGPL-2.1-or-later
  # -k/--stack-trace with libdw: libdw.a and its headers are in libdw/ of the elfutils package (only perf and strace
  # name it); the static link also needs libelf (in lib/) and zlib. --with-libdw=DIR puts -L DIR/lib only into
  # strace_LDFLAGS, while the disable_ptrace* programs link strace_LDADD (with -ldw) without it: LDFLAGS for all
  configure_std --enable-mpers=no --disable-gcc-Werror --with-libdw="$DEPROOT/libdw" libdw_LIBS="-lelf -lz" \
    LDFLAGS="$LDFLAGS -L$DEPROOT/libdw/lib" --without-libunwind --without-libiberty
  make -j"$JOBS"
  install_bin src/strace strace
}
