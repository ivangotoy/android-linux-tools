# libedit: NetBSD editline (line editing and history, static) for the sqlite3 shell
VERSION=20260512-3.1
# thrysoee.dk answers scripted downloads with a browser check (HTTP 454): the same file from Debian's snapshot
# archive, by its content address (SHA-1 of libedit_3.1-20260512.orig.tar.gz)
URL=https://snapshot.debian.org/file/b2ccdbec187a5ad4338ff6f75f8a190fdabe2c5f
TARBALL=libedit-$VERSION.tar.gz
SHA256=432d5e7ea8b0116dd39f2eca7bc11d0eed77faa6b77ea526ace89907c23ea4a0
CHECKSUM_SOURCE="no signature or checksum published by upstream (thrysoee.dk/editline/libedit-$VERSION.tar.gz); fetched from snapshot.debian.org by content address (SHA-1 b2ccdbec187a5ad4338ff6f75f8a190fdabe2c5f, Debian libedit 3.1-20260512-1 orig.tar.gz); sha256 equal to termux-packages packages/libedit's pin of the upstream tarball and to Ubuntu's listing of the orig.tar.gz"
LICENSE="BSD-3-Clause AND BSD-2-Clause"
# tgetent and the terminfo of the module
DEPS="ncurses"
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices src/chartype.c src/eln.c src/filecomplete.c src/literal.c src/readline.c \
    src/read.h src/reallocarr.c src/vis.c
  # as Termux: bionic does not define __STDC_ISO_10646__ (chartype.h requires it) or NBBY. HAVE_WCSDUP: wcsdup.c
  # tests it before it includes config.h, so it would define a second wcsdup next to bionic's (libc.a: duplicate
  # symbol in the static sqlite3 link)
  configure_std --disable-examples CFLAGS="$CFLAGS -D__STDC_ISO_10646__=201103L -DNBBY=CHAR_BIT -DHAVE_WCSDUP=1"
  make -j"$JOBS" -C src
  # libedit.a, histedit.h and editline/readline.h for dependants (sqlite)
  install_lib -C src install
}
