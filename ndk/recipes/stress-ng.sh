# stress-ng: stress tests for CPU, memory, I/O, file systems, scheduler, system calls and more (several hundred
# stressors), linked statically as upstream's README describes for Android (STATIC=1 with the NDK clang).
VERSION=0.22.02
URL=https://github.com/ColinIanKing/stress-ng/archive/refs/tags/V$VERSION.tar.gz
TARBALL=stress-ng-$VERSION.tar.gz
SHA256=860004ce7484311b3296fc52796fbbc34dfb7f644a769bbd4e03935b7a1b0ccb
CHECKSUM_SOURCE="GitHub tag archive of the signed tag V$VERSION (tag object e8e8443c56e7ea4054e4f12cbdff0ee195fd6120, commit e1a93515da37db1e1b0d07f6ed932c83b7cefd3d; Colin Ian King key 7062DAA4F001B9C6616700CF68C287DFC6A80226 from keyserver.ubuntu.com); its files equal git archive of the tag; sha256 recorded at pin time"
LICENSE="GPL-2.0-or-later"
build() {
  # KERNEL: upstream takes it from the build host's uname -s; PRESERVE_CFLAGS keeps the CFLAGS of ndk/lib/env.sh
  make -j"$JOBS" CC="$CC" CXX="$CXX" STATIC=1 KERNEL=Linux PRESERVE_CFLAGS=1 VERBOSE=1 stress-ng
  install_bin stress-ng stress-ng
}
