# perf (Linux performance counters and tracing tool) from tools/perf of a longterm kernel release, linked fully
# static: libelf and libdw (elfutils recipe), libtraceevent, zstd, liblzma (xz recipe), the NDK zlib, the kernel
# tree's own libbpf, libperf, libapi, libsubcmd and libsymbol, and the BPF skeletons (perf stat --bpf-counters,
# perf lock contention -b, perf record --off-cpu, ...). The arm64 PMU event tables (jevents) are compiled in.
# Without python and perl scripting, the slang TUI, GTK, libunwind, libnuma, libpfm4, babeltrace2, capstone, LLVM
# (disassembly and source lines through libLLVM), libbfd, debuginfod and Java (jvmti).
VERSION=6.18.67
URL=https://cdn.kernel.org/pub/linux/kernel/v6.x/linux-$VERSION.tar.xz
SHA256=5101aecb9198c8153f6915b5f5186333b8e5f01b7f19ae465f39c14dc3a0a54c
SRCDIR=linux-$VERSION
# bootstrap bpftool for the BPF skeletons: the release source the bpftool recipe pins (SKIP_CRYPTO; the kernel
# tree's tools/bpf/bpftool always links libcrypto, which the builder has no host library for)
BPFTOOL_VERSION=7.8.1
EXTRA_SRCS=("https://github.com/libbpf/bpftool/releases/download/v$BPFTOOL_VERSION/bpftool-libbpf-v$BPFTOOL_VERSION-sources.tar.gz fed76b7acb54d810cc3982eb6394726010114977542fd146695887a7d904b60c")
CHECKSUM_SOURCE="kernel.org detached signature linux-$VERSION.tar.sign (over the uncompressed tar), Greg Kroah-Hartman key 647F28654894E3BD457199BE38DBBDC86092693E; sha256 equals the entry in kernel.org v6.x/sha256sums.asc; the bpftool $BPFTOOL_VERSION sources: the pin of the bpftool recipe"
# SPDX tags of the compiled sources: GPL-2.0-only (perf, most of tools/), GPL-2.0-or-later (the x86 instruction
# decoder of the Intel PT decoder), LGPL-2.1-only (tools/lib/zalloc.c, some of tools/perf/trace/beauty),
# LGPL-2.1-only OR BSD-2-Clause (libbpf, libperf, libapi, the generated skeletons), GPL-2.0-only OR BSD-2-Clause
# (the BPF programs), the uapi headers with the Linux-syscall-note
LICENSE="GPL-2.0-only AND GPL-2.0-or-later AND LGPL-2.1-only AND (LGPL-2.1-only OR BSD-2-Clause) AND (GPL-2.0-only OR BSD-2-Clause) AND GPL-2.0-only WITH Linux-syscall-note AND (Apache-2.0 OR MIT)"
DEPS="elfutils libtraceevent zstd xz"
# features the build must have (FEATURE-DUMP / .config-detected); a missing one stops the recipe
ALT_PERF_FEATURES="feature-libelf=1 feature-libdw=1 feature-libtraceevent=1 feature-zlib=1 feature-lzma=1
  feature-libzstd=1"
ALT_PERF_CONFIG="CONFIG_LIBELF=y CONFIG_LIBDW=y CONFIG_LIBDW_DWARF_UNWIND=y CONFIG_DWARF_UNWIND=y
  CONFIG_LIBTRACEEVENT=y CONFIG_TRACE=y CONFIG_ZLIB=y CONFIG_LZMA=y CONFIG_ZSTD=y CONFIG_LIBBPF=y
  CONFIG_PERF_BPF_SKEL=y CONFIG_CXX_DEMANGLE=y"
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices tools/perf/util/demangle-rust-v0.c tools/perf/util/demangle-rust-v0.h
  local top=$PWD p=$PWD/tools/perf f
  # one-word helpers on PATH: perf's makefiles look PKG_CONFIG up as one executable name; BPF skeleton objects are
  # compiled by the NDK clang with the build directory mapped out of their BTF line info
  mkdir -p alt-bin
  printf '%s\n' '#!/bin/sh' 'exec pkgconf --static "$@"' > alt-bin/alt-pkg-config
  printf '%s\n' '#!/bin/sh' "exec clang -ffile-prefix-map=$B/src=/usr/src \"\$@\"" > alt-bin/alt-bpf-clang
  chmod +x alt-bin/alt-pkg-config alt-bin/alt-bpf-clang
  export PATH="$top/alt-bin:$PATH" PKG_CONFIG=alt-pkg-config
  # the bootstrap bpftool that generates the skeletons runs on the build host: built first with gcc, the host
  # libelf and zlib and none of the target flags (perf's own rule would pass the target LDFLAGS to its link), where
  # perf's rule looks for it
  rm -rf alt-bpftool
  mkdir -p alt-bpftool "$p/util/bpf_skel/.tmp"
  tar -xf "$DL/bpftool-libbpf-v$BPFTOOL_VERSION-sources.tar.gz" -C alt-bpftool --strip-components=1 --no-same-owner
  env -u CFLAGS -u CXXFLAGS -u CPPFLAGS -u LDFLAGS make -j"$JOBS" -C alt-bpftool/src OUTPUT="$p/util/bpf_skel/.tmp/" \
    CC=gcc HOSTCC=gcc AR=ar LD=ld SKIP_CRYPTO=1 bootstrap
  test -x "$p/util/bpf_skel/.tmp/bootstrap/bpftool"
  # static branch of perf's makefiles (LDFLAGS has -static): the libdw link lines and probe add -lbz2 and -lebl
  # (libebl is inside libdw.a since elfutils 0.177; elfutils is built without bzip2), the pthread-barrier probe adds
  # -lpthread (in bionic's libc): empty archives for those names, as the ecapture recipe does for -lpthread.
  # libelf.a needs -lz in every feature probe. C++ demangling: __cxa_demangle from the NDK's static libc++abi in
  # place of -lstdc++ (as the ltrace recipe).
  mkdir -p alt-lib
  $AR rc alt-lib/libbz2.a
  $AR rc alt-lib/libebl.a
  $AR rc alt-lib/libpthread.a
  # qsort_r() (util/symbol-elf.c) is API 36: not declared at API 35 but present in the static libc.a (as the
  # bpftool recipe); the header is also force-included into perf's assembler sources, hence the guard
  printf '%s\n' '#ifndef __ASSEMBLER__' '#include <stddef.h>' \
    'void qsort_r(void *, size_t, size_t, int (*)(const void *, const void *, void *), void *);' '#endif' > alt-qsort_r.h
  export LDFLAGS="$LDFLAGS -L$top/alt-lib -lz -l:libc++abi.a"
  # perf builds libbpf with EXTRA_CFLAGS=-fPIC only: the sysroot headers (libelf.h) through CPATH. bionic's
  # <sys/cdefs.h> defines __always_inline without `inline`, so tools/include/linux/compiler.h keeps it and its unused
  # static helpers warn; libperf and libbpf build with -Werror of their own: that warning stays a warning.
  export CPATH="$DEPROOT/include"
  # tools/perf/Makefile unexports MAKEFLAGS: the variables below reach Makefile.perf and Makefile.config as
  # environment variables, which set their ?= and ifdef switches (assigned paths are changed by patch 0005)
  make -j"$JOBS" -C tools/perf V=1 ARCH=arm64 CROSS_COMPILE="$TARGET$API-" CC="$CC -Wno-error=unused-function" \
    CXX="$CXX" AR="$AR" LD="$LD" \
    HOSTCC=gcc HOSTLD=ld HOSTAR=ar CLANG=alt-bpf-clang PYTHON=python3 PYTHON_CONFIG=/bin/false \
    EXTRA_CFLAGS="$CFLAGS $CPPFLAGS -include $top/alt-qsort_r.h" WERROR=0 prefix=/system/etc/android-linux-tools \
    LIBDW_DIR="$DEPROOT/libdw" EXCLUDE_EXTLIBS=-lstdc++ \
    NO_LIBPYTHON=1 NO_SLANG=1 NO_JVMTI=1 NO_LIBNUMA=1 NO_LIBPFM4=1 NO_BABELTRACE2=1 NO_CAPSTONE=1 NO_LIBLLVM=1 \
    NO_LIBDEBUGINFOD=1 NO_SDT=1 NO_SHELLCHECK=1
  local miss=
  for f in $ALT_PERF_FEATURES; do grep -qx "$f" "$p/FEATURE-DUMP" || miss="$miss $f"; done
  for f in $ALT_PERF_CONFIG; do grep -qx "$f" "$p/.config-detected" || miss="$miss $f"; done
  test -f tools/build/feature/test-bionic.bin || miss="$miss feature-bionic"
  if [ -n "$miss" ]; then
    echo "perf: features missing:$miss" >&2
    exit 1
  fi
  install_bin "$p/perf" perf
  # runtime data read through the compiled-in prefix (patch 0005): report tips (perf report) and the syscall groups
  # of perf trace -e
  local rt=$OUT/data/rt/perf
  rm -rf "$rt"
  mkdir -p "$rt/share/perf/tips" "$rt/share/perf/strace/groups"
  cp "$p/Documentation/tips.txt" "$rt/share/perf/tips/"
  cp "$p"/trace/strace/groups/* "$rt/share/perf/strace/groups/"
  # licences: the kernel's COPYING (read by build.sh) and the LICENSES/ texts the compiled sources name
  cp LICENSES/preferred/GPL-2.0 LICENSE.GPL-2.0
  cp LICENSES/preferred/LGPL-2.1 LICENSE.LGPL-2.1
  cp LICENSES/preferred/BSD-2-Clause LICENSE.BSD-2-Clause
  cp LICENSES/preferred/MIT LICENSE.MIT
  cp LICENSES/exceptions/Linux-syscall-note LICENSE.Linux-syscall-note
}
