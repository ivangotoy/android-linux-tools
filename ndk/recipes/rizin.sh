# rizin: reverse engineering framework (rizin, rz-bin, rz-asm, rz-hash, rz-diff, rz-find, rz-gg, rz-ax, rz-run,
# rz-sign, rz-ar). Built as upstream builds its Android release (BUILDING.md, .github/meson-android-aarch64.ini):
# static libraries, static runtime and the "blob" (one executable for all programs), with the bundled subprojects
# (capstone, tree-sitter, libzip, zlib, xz, lz4, zstd, pcre2, ...) of the source release.
VERSION=0.9.1
URL=https://github.com/rizinorg/rizin/releases/download/v$VERSION/rizin-src-v$VERSION.tar.xz
SRCDIR=rizin-v$VERSION
SHA256=7ac1cd7daca7afdda742e15478b1f747fc1f813e496fee71839d1e109e543dca
CHECKSUM_SOURCE="no upstream signature; sha256 equals the GitHub release asset digest (tag v$VERSION -> commit c3a90e9226d977f58f4e9c75f78fa6b07afe13c7); zydis and zycore-c GitHub commit archives (licence files only): sha256 recorded at pin time"
LICENSE="LGPL-3.0-only AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND MIT AND NCSA AND CC0-1.0 AND ISC"
# the licence files of zydis 4.1.0 and of the Zycore it bundles (the in-tree amalgamated copy, subprojects/zydis, keeps
# only the permission text, without the copyright line): GitHub archives of zydis tag v4.1.0 (commit 569320ad...) and of
# its dependencies/zycore submodule commit at that tag (74620eef...); only their LICENSE files are used
EXTRA_SRCS=(
  "https://github.com/zyantific/zydis/archive/569320ad3c4856da13b9dbf1f0d9e20bda63870e.tar.gz e091f7925fcf3a0fa72d2dc5b89d262f082397677a49cb69dd80578b54ab6254"
  "https://github.com/zyantific/zycore-c/archive/74620eefd233bec20daeb66e78e744ff06e273b7.tar.gz 51717e66bc94966ecc8ae415b2d90aae5e624d8da9198332a1e81aa898f82a55"
)
build() {
  local alt=/system/etc/android-linux-tools f
  # meson cross file: the NDK compiler and the flags of env.sh for the target (in a cross build meson gives the
  # CFLAGS/LDFLAGS environment variables to the native helper programs, so they are unset below)
  q() { printf "'%s'," "$@" | sed 's/,$//'; }
  cat > alt-cross.ini <<INI
[binaries]
c = '$CC'
cpp = '$CXX'
ar = '$AR'
strip = '$STRIP'
pkg-config = 'false'
[built-in options]
c_args = [$(q $CFLAGS)]
cpp_args = [$(q $CXXFLAGS)]
c_link_args = [$(q $LDFLAGS)]
cpp_link_args = [$(q $LDFLAGS)]
[host_machine]
system = 'android'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
INI
  # a cross build compiles pcre2 and softfloat a second time for the builder (generators run during the build);
  # upstream's wraps clone them with git (pcre2_cross_native = the pcre2 10.47 commit, softfloat_cross_native =
  # the same revision as softfloat). Use the copies bundled in the source release instead: no download
  cp -a subprojects/softfloat subprojects/softfloat_cross_native
  cp -a subprojects/pcre2-10.47 subprojects/pcre2_cross_native
  cp subprojects/packagefiles/pcre2_cross_native/meson.build subprojects/pcre2_cross_native/meson.build
  # prefix = the module runtime tree: the data files (share/rizin: sdb databases, signatures of the formats, themes,
  # fortunes, ...) are found by their compiled-in path /system/etc/android-linux-tools/share/rizin
  env -u CC -u CXX -u CPP -u CFLAGS -u CXXFLAGS -u CPPFLAGS -u LDFLAGS -u AR -u LD -u STRIP -u RANLIB -u NM -u OBJCOPY -u OBJDUMP -u READELF \
  meson setup alt-build --cross-file alt-cross.ini --buildtype=release --default-library=static --prefix="$alt" \
    --wrap-mode=nodownload -Dblob=true -Dstatic_runtime=true -Dcli=enabled -Denable_tests=false -Denable_rz_test=false \
    -Dregenerate_cmds=disabled -Dinstall_sigdb=false -Dsubprojects_check=false
  ninja -C alt-build -j"$JOBS"
  rm -rf alt-dest
  DESTDIR="$PWD/alt-dest" meson install -C alt-build --no-rebuild
  install_bin "alt-dest$alt/bin/rizin" rizin
  local t="$OUT/data/rt/rizin/share"
  rm -rf "$OUT/data/rt/rizin"
  mkdir -p "$t"
  (cd "alt-dest$alt/share" && find rizin -type f | sort) | while read -r f; do
    mkdir -p "$t/$(dirname "$f")"
    cp "alt-dest$alt/share/$f" "$t/$f"
  done
  [ "$(find "$t/rizin" -type f | wc -l)" -gt 50 ]
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices librz/arch/isa/cil/opcodes_double.def \
    librz/arch/isa/cil/opcodes_prefix.def librz/arch/isa/cil/opcodes_single.def librz/arch/isa/dcpu16/asm.c \
    librz/arch/isa/i8080/i8080dis.c librz/arch/isa/i8080/i8080dis.h librz/arch/isa/lm32/lm32_isa.h \
    librz/arch/p/analysis/analysis_riscv_cs.c librz/arch/p/analysis/analysis_riscv_utils.h \
    librz/arch/p/arch_riscv_cs.c librz/arch/p/arch_riscv_extension_parser.inc librz/arch/p/asm/asm_lm32.c \
    librz/arch/p/asm/asm_riscv_cs.c librz/core/basefind.c librz/hash/algorithms/murmur3/murmur3.c \
    librz/hash/algorithms/murmur3/murmur3.h librz/hash/algorithms/sha2/sha2.c librz/hash/algorithms/sha2/sha2.h \
    librz/hash/algorithms/sha3/sha3.c librz/hash/algorithms/sha3/sha3.h librz/hash/randomart.c \
    librz/include/rz_basefind.h librz/include/rz_skiplist.h librz/include/rz_util/ht_inc.h \
    librz/include/rz_util/ht_pp.h librz/include/rz_util/ht_pu.h librz/include/rz_util/ht_sp.h \
    librz/include/rz_util/ht_ss.h librz/include/rz_util/ht_su.h librz/include/rz_util/ht_up.h \
    librz/include/rz_util/ht_uu.h librz/include/rz_util/rz_set.h librz/magic/magic-common.c librz/magic/magic-load.c \
    librz/magic/magic-test.c librz/util/base85.c librz/util/ht/ht_inc.c librz/util/ht/ht_pp.c librz/util/ht/ht_pu.c \
    librz/util/ht/ht_sp.c librz/util/ht/ht_ss.c librz/util/ht/ht_su.c librz/util/ht/ht_up.c librz/util/ht/ht_uu.c \
    librz/util/rbtree.c librz/util/sdb/src/diff.c librz/util/sdb/src/text.c librz/util/set.c librz/util/skiplist.c \
    subprojects/capstone-next/MCAsmInfo.h subprojects/capstone-next/arch/BPF/BPFConstants.h \
    subprojects/capstone-next/arch/BPF/BPFDisassembler.c subprojects/capstone-next/arch/BPF/BPFInstPrinter.c \
    subprojects/capstone-next/arch/BPF/BPFMapping.c subprojects/capstone-next/arch/M68K/M68KDisassembler.c \
    subprojects/capstone-next/include/capstone/bpf.h subprojects/zstd-1.5.7/lib/common/threading.h \
    subprojects/zstd-1.5.7/lib/common/xxhash.c subprojects/zstd-1.5.7/lib/common/xxhash.h \
    subprojects/zstd-1.5.7/lib/dictBuilder/divsufsort.h subprojects/zstd-1.5.7/lib/legacy/zstd_v05.c \
    subprojects/zstd-1.5.7/lib/legacy/zstd_v05.h subprojects/zstd-1.5.7/lib/legacy/zstd_v06.c \
    subprojects/zstd-1.5.7/lib/legacy/zstd_v06.h subprojects/zstd-1.5.7/lib/legacy/zstd_v07.c \
    subprojects/zstd-1.5.7/lib/legacy/zstd_v07.h
  # licence texts of rizin (REUSE: LICENSES/) and of the bundled subprojects
  for f in LICENSES/*.txt; do cp "$f" "LICENSE.$(basename "$f" .txt)"; done
  cp COPYING.LESSER LICENSE.COPYING.LESSER
  alt_subproject_licenses
  tar -xzOf "$DL/569320ad3c4856da13b9dbf1f0d9e20bda63870e.tar.gz" zydis-569320ad3c4856da13b9dbf1f0d9e20bda63870e/LICENSE \
    > LICENSE.subproject-zydis-LICENSE
  tar -xzOf "$DL/74620eefd233bec20daeb66e78e744ff06e273b7.tar.gz" zycore-c-74620eefd233bec20daeb66e78e744ff06e273b7/LICENSE \
    > LICENSE.subproject-zydis-zycore-LICENSE
  grep -q '^Copyright (c) .* Florian Bernd' LICENSE.subproject-zydis-LICENSE
  grep -q '^Copyright (c) .* Florian Bernd' LICENSE.subproject-zydis-zycore-LICENSE
}
# licence texts of the bundled subprojects (run in the source tree after the meson build)
alt_subproject_licenses() {
  local s d c f
  # The subprojects meson configured (alt-build/meson-info/intro-projectinfo.json; directory: the "directory" of the
  # subproject's .wrap, else its name): every top-level COPYING*, LICENSE*, LICENCE*, License*, NOTICE* and
  # LICENSES/* file, plus the texts a subproject keeps elsewhere:
  #   libmspack: libmspack/COPYING.LIB (LGPL-2.1; mspack/*.c: "LGPL version 2.1, see the file COPYING.LIB")
  #   lz4: lib/LICENSE (BSD-2-Clause; the top-level LICENSE only points to it)
  #   zydis: the MIT licence block at the top of amalgamated-dist/Zydis.c (the in-tree copy has no licence file;
#     build() adds zydis' and Zycore's upstream LICENSE files from EXTRA_SRCS)
  # A subproject that yields no licence text stops the build, except these, whose texts are rizin's own LICENSES/
  # copied above (their sources carry SPDX lines for these licences; rzwinkd's data header profiles.h has none):
  #   rzar rzgdb rzheap rzqnx rzwinkd: rizin's own code (LGPL-3.0-only; rzqnx also GPL-2.0-only, GPL-2.0-or-later,
  #     GPL-3.0-or-later)
  #   rizin-shell-parser: grammar.js and src/scanner.c are SPDX LGPL-3.0-only
  #   nettle: rizin's copy of GNU Nettle 3.7.3, every file SPDX LGPL-3.0-only
  python3 -I -c 'import json, sys; [print(s["name"]) for s in json.load(open(sys.argv[1]))["subprojects"]]' \
    alt-build/meson-info/intro-projectinfo.json > alt-subprojects.txt
  [ "$(wc -l < alt-subprojects.txt)" -gt 10 ]
  while read -r s; do
    d=
    if [ -f "subprojects/$s.wrap" ]; then d=$(sed -n 's/^directory *= *//p' "subprojects/$s.wrap"); fi
    d=subprojects/${d:-$s}
    [ -d "$d" ]
    c=0
    for f in $(cd "$d" && ls -d COPYING* LICENSE* LICENCE* License* NOTICE* LICENSES/* 2>/dev/null); do
      if [ -f "$d/$f" ]; then
        cp "$d/$f" "LICENSE.subproject-$(basename "$d")-$(echo "$f" | tr '/' '_')"
        c=$((c + 1))
      fi
    done
    case "$s" in
      libmspack)
        cp "$d/libmspack/COPYING.LIB" LICENSE.subproject-libmspack-COPYING.LIB
        c=$((c + 1)) ;;
      zydis)
        sed -n '1,/^ \* SOFTWARE\.$/p' "$d/amalgamated-dist/Zydis.c" | sed -n '/Zyan Disassembler Library/,$p' \
          > LICENSE.subproject-zydis-Zydis.c-header
        grep -q 'Permission is hereby granted' LICENSE.subproject-zydis-Zydis.c-header
        c=$((c + 1)) ;;
      lz4)
        # the top-level LICENSE only points to lib/LICENSE (BSD-2-Clause, the library rizin links)
        cp "$d/lib/LICENSE" "LICENSE.subproject-$(basename "$d")-lib_LICENSE"
        c=$((c + 1)) ;;
      rzar|rzgdb|rzheap|rzqnx|rzwinkd|rizin-shell-parser|nettle) c=$((c + 1)) ;;
    esac
    if [ "$c" = 0 ]; then
      echo "no licence text for rizin subproject $s ($d)" >&2
      exit 1
    fi
  done < alt-subprojects.txt
}
