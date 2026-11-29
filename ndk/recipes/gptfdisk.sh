# GPT fdisk: gdisk, sgdisk, cgdisk and fixparts (C++)
VERSION=1.0.10
URL=https://downloads.sourceforge.net/project/gptfdisk/gptfdisk/$VERSION/gptfdisk-$VERSION.tar.gz
SHA256=2abed61bc6d2b9ec498973c0440b8b804b7a72d7144069b5a9209b2ad693a282
CHECKSUM_SOURCE="no upstream checksum or signature published; sha256 pinned at download (same file as Alpine aports main/gptfdisk, sha512, termux-packages root-packages/gptfdisk and buildroot package/gptfdisk, sha256)"
# file headers: "GNU GPL version 2" (gdisk.cc, sgdisk.cc, gpt.cc, ...) or "version 2 ... or any later version"
# (cgdisk.cc, gptcurses.cc, ...); COPYING is the GPL version 2
LICENSE="GPL-2.0-only AND GPL-2.0-or-later"
# util-linux: libuuid (new partition GUIDs); popt: sgdisk's options; ncurses: cgdisk
DEPS="util-linux popt ncurses"
build() {
  # TARGET (aarch64-linux-android in env.sh) selects the Makefile's settings: linux is upstream's default
  make -j"$JOBS" TARGET=linux CXX="$CXX" CXXFLAGS="$CXXFLAGS $CPPFLAGS -D_FILE_OFFSET_BITS=64" LDFLAGS="$LDFLAGS" \
    gdisk sgdisk cgdisk fixparts
  local p
  for p in gdisk sgdisk cgdisk fixparts; do install_bin "$p" "$p"; done
}
