VERSION=5.8.5
URL=https://github.com/tukaani-project/xz/releases/download/v$VERSION/xz-$VERSION.tar.xz
SHA256=753b33d20371fc0765e202763ef7771000b255fcb0b73951cf8c2baa86be47d2
CHECKSUM_SOURCE="detached signature $URL.sig, Lasse Collin key 3690C240CE51B4670D30AD1C38EE757D69184620"
LICENSE="0BSD AND GPL-2.0-or-later"
build() {
  configure_std --enable-sandbox=no --disable-doc --disable-scripts --disable-lzmainfo --disable-lzmadec \
    --disable-xzdec --disable-lzma-links
  make -j"$JOBS" LDFLAGS="$LT_LDFLAGS"
  install_bin src/xz/xz xz
  # liblzma.a + headers for dependants (bcc's MiniDebugInfo reader, bpftrace)
  install_lib -C src/liblzma install
}
