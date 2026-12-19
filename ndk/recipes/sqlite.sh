VERSION=3.55.0
URL=https://www.sqlite.org/2026/sqlite-autoconf-3550000.tar.gz
SRCDIR=sqlite-autoconf-3550000
SHA256=1d9c4569215c99f8e8e1c4a8aa405a89105de45bb1ce010a6bfba9dfa74049e8
# full source tree of the same release for tool/sqldiff.c and tool/sqlite3_rsync.c (not in the autoconf tarball)
EXTRA_SRCS=("https://www.sqlite.org/2026/sqlite-src-3550000.zip 253298b330bb5c78035db3334610b7aad3f03f92f6079a667ab22d58e3c91a8f")
CHECKSUM_SOURCE="SHA3-256 21ba795069fe2197759d1622c281c299e1953c6640c327bc5604e2b0a8367a27 published on sqlite.org/download.html (verified at pin time); sqlite-src-3550000.zip: SHA3-256 1f452f4ec87773effe57e6cb21a437383b90837d4ad68873de3cecca3c193f0f published there (verified at pin time)"
LICENSE=blessing
# line editing and history of the sqlite3 shell
DEPS="libedit"
build() {
  # amalgamation + CLI shell compiled directly (no extension loading); the shell edits lines with libedit
  # (HAVE_EDITLINE: <editline/readline.h>, readline-style completion), which needs ncurses' tgetent
  $CC $CPPFLAGS $CFLAGS -DSQLITE_THREADSAFE=1 -DSQLITE_OMIT_LOAD_EXTENSION -DSQLITE_ENABLE_FTS5 \
    -DSQLITE_ENABLE_RTREE -DSQLITE_ENABLE_DBSTAT_VTAB -DSQLITE_ENABLE_MATH_FUNCTIONS -DHAVE_USLEEP -DHAVE_EDITLINE=1 \
    shell.c sqlite3.c $LDFLAGS -ledit -lncurses -lm -o sqlite3
  install_bin sqlite3 sqlite3
  # sqldiff and sqlite3_rsync as main.mk builds them: the tool source with the amalgamation
  unzip -q -o "$DL/sqlite-src-3550000.zip" 'sqlite-src-3550000/tool/sqldiff.c' 'sqlite-src-3550000/tool/sqlite3_rsync.c' \
    'sqlite-src-3550000/ext/misc/sqlite3_stdio.h' 'sqlite-src-3550000/ext/misc/sqlite3_stdio.c' \
    'sqlite-src-3550000/LICENSE.md'
  # the autoconf tarball has no licence file: the public-domain dedication of the source tree
  cp sqlite-src-3550000/LICENSE.md LICENSE.md
  $CC $CPPFLAGS $CFLAGS -I. -Isqlite-src-3550000/ext/misc -DSQLITE_THREADSAFE=0 -DSQLITE_OMIT_LOAD_EXTENSION \
    sqlite-src-3550000/tool/sqldiff.c sqlite3.c $LDFLAGS -lm -o sqldiff
  $CC $CPPFLAGS $CFLAGS -I. -DSQLITE_ENABLE_DBPAGE_VTAB -DSQLITE_THREADSAFE=0 -DSQLITE_OMIT_LOAD_EXTENSION -DSQLITE_OMIT_DEPRECATED \
    sqlite-src-3550000/tool/sqlite3_rsync.c sqlite3.c $LDFLAGS -lm -o sqlite3_rsync
  install_bin sqldiff sqldiff
  install_bin sqlite3_rsync sqlite3_rsync
}
