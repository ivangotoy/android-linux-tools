VERSION=9.4
URL=https://www.nano-editor.org/dist/v9/nano-$VERSION.tar.xz
SHA256=f3b688f50d7458cd6cfcea1200a8dad7405fe92da7036200eb7ecf42480c99be
CHECKSUM_SOURCE="detached signature $URL.asc, Benno Schulenberg key 168E6F4297BFD7A79AFD4496514BBE2EB8E1961F"
LICENSE=GPL-3.0-or-later
DEPS="ncurses"
build() {
  configure_std --enable-utf8 --disable-libmagic --disable-speller --with-wordbounds
  make -j"$JOBS"
  install_bin src/nano nano
}
