# trace-cmd: front end for the kernel's ftrace (record, report, start/stop/show, stat, list, profile, stream, ...),
# with libtracecmd, libtracefs and libtraceevent linked statically and trace data compression with zlib and zstd.
# Dynamic: trace-cmd record -N and trace-cmd listen resolve host names (getaddrinfo()).
VERSION=3.4
URL=https://git.kernel.org/pub/scm/utils/trace-cmd/trace-cmd.git/snapshot/trace-cmd-v$VERSION.tar.gz
SRCDIR=trace-cmd-v$VERSION
SHA256=604085ab395cc2cb84397dc3d209ea0d0b15ae506f8ea91ff45c86e5a050213c
CHECKSUM_SOURCE="git.kernel.org snapshot of the signed tag trace-cmd-v$VERSION (tag object 679e33631371eec676561dd884898d473568558c, commit 3ce20923b3efa60d417da7acc8a327615fbd1419; Steven Rostedt key 5ED9A48FC54C0A22D1D0804CEBC26CDB5A56DE73, signing subkey 514B0EDE3C387F944FB3799329E574109AEBFAAA, from kernel.org pgpkeys.git); its files equal git archive of the tag; sha256 recorded at pin time"
LICENSE="GPL-2.0-only AND LGPL-2.1-only"
DEPS="libtraceevent libtracefs zstd"
LINKAGE=dynamic
build() {
  # the GPL-2.0 text of the program (COPYING only points to it)
  cp LICENSES/GPL-2.0 LICENSE.GPL-2.0
  # bionic has pthread and rt functions in libc: no -lpthread/-lrt; no libaudit, no python bindings; libz.so of
  # the system (zlib is detected with a test link). glibc's __bswap_64 is bionic's __swap64 (as AOSP's
  # external/trace-cmd Android.bp). CFLAGS from the environment: the Makefile appends its feature defines to it.
  export CFLAGS="$CFLAGS $CPPFLAGS -D__bswap_64=__swap64"
  make -j"$JOBS" V=1 CC="$CC" AR="$AR" prefix=/usr \
    libdir_relative=lib LPTHREAD= LRT= NO_AUDIT=1 NO_PYTHON=1 trace-cmd
  install_bin tracecmd/trace-cmd trace-cmd
}
