# stress-ng: stress tests for CPU, memory, I/O, file systems, scheduler, system calls and more (several hundred
# stressors), linked statically as upstream's README describes for Android (STATIC=1 with the NDK clang).
VERSION=0.22.03
URL=https://github.com/ColinIanKing/stress-ng/archive/refs/tags/V$VERSION.tar.gz
TARBALL=stress-ng-$VERSION.tar.gz
SHA256=b08a98459fd4570f0638315dd88ae0b29e117d19e46651349d81997a25335fc4
CHECKSUM_SOURCE="GitHub tag archive of the signed tag V$VERSION (tag object 38dc7ca1e261518c2413b7ba9b41356d83a00e3e, commit a1730eb8ba7b64485869684912a95b582f9ff376; Colin Ian King key 7062DAA4F001B9C6616700CF68C287DFC6A80226 from keyserver.ubuntu.com); its files equal git archive of the tag; sha256 recorded at pin time"
LICENSE="GPL-2.0-or-later"
build() {
  # KERNEL: upstream takes it from the build host's uname -s; PRESERVE_CFLAGS keeps the CFLAGS of ndk/lib/env.sh
  make -j"$JOBS" CC="$CC" CXX="$CXX" STATIC=1 KERNEL=Linux PRESERVE_CFLAGS=1 VERBOSE=1 stress-ng
  install_bin stress-ng stress-ng
}
