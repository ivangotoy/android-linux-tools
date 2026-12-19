# shellcheck shell=bash disable=SC1091
# Optional features of recipes (ndk/recipes/*.sh): build() runs as ndk/build.sh runs it (bash -eo pipefail, the
# recipe sourced) in a made-up source directory, with the build commands stubbed. The stubs log each call with its
# arguments to calls; the cases check what the recipe asks configure/cargo for and that its own checks stop it.
. "$ALT_TESTS/lib.sh"
h=$(alt_scratch) || exit 2
mkdir -p "$h/bin"
# stub programs: log "<name> <args>" (cargo also the PCRE2_SYS_STATIC it sees); cargo tree prints $ALT_CRATES
# (name@version words) as cargo tree --format '{p}|{l}' does; rustc --print sysroot prints $ALT_SYSROOT; make DESTDIR=X makes X$ALT_MKDIR
for c in make cargo rustc autoreconf; do
  cat > "$h/bin/$c" <<'EOF'
#!/bin/sh
n=$(basename "$0")
echo "$n $* PCRE2_SYS_STATIC=${PCRE2_SYS_STATIC-unset}" >> "$ALT_CALLS"
# make install into DESTDIR=X: create X$ALT_MKDIR, the directory build() copies out of the install
for a in "$@"; do case "$a" in DESTDIR=*) [ -z "${ALT_MKDIR:-}" ] || mkdir -p "${a#DESTDIR=}$ALT_MKDIR" ;; esac; done
case "$n $1" in
  "cargo tree") for c in $ALT_CRATES; do echo "${c%@*} v${c#*@}|MIT"; done ;;
  "rustc --print") echo "$ALT_SYSROOT" ;;
esac
exit 0
EOF
  chmod 755 "$h/bin/$c"
done
# the function stubs and variables of ndk/lib/env.sh that build() uses; REAL_NOTICES=1 keeps the real
# alt_source_notices (taken from env.sh) instead of the logging stub
cat > "$h/frun.sh" <<'EOF'
set -eo pipefail
DL=$1/dl DEPROOT=/deproot B=$1/b OUT=$1/out PKGDIR=$1/pkg SRCROOT=$1/srcroot NAME=$2 CC=cc CXX=c++ AR=ar
CFLAGS=-O2 CXXFLAGS=-O2 CPPFLAGS= LDFLAGS= LDFLAGS_BASE= LT_LDFLAGS= JOBS=1 API=35 TARGET=aarch64-linux-android
configure_std() { echo "configure_std $*" >> "$ALT_CALLS"; }
install_bin() { echo "install_bin $*" >> "$ALT_CALLS"; }
install_lib() { echo "install_lib $*" >> "$ALT_CALLS"; }
if [ "${REAL_NOTICES:-}" = 1 ]; then
  eval "$(sed -n '/^alt_source_notices() {$/,/^}$/p' "$ALT_TREE/ndk/lib/env.sh")"
else
  alt_source_notices() { echo "alt_source_notices $*" >> "$ALT_CALLS"; }
fi
. "$ALT_TREE/ndk/recipes/$2.sh"
cd "$1/src"
build
EOF
# frun RECIPE DIR: run RECIPE's build() in DIR/src (calls logged to DIR/calls); prints the output and rc=<status>
frun() {
  (ALT_CALLS=$2/calls ALT_TREE=$ALT_TREE PATH="$h/bin:$PATH" bash "$h/frun.sh" "$2" "$1" 2>&1; echo "rc=$?")
}
# deps RECIPE: the recipe's DEPS
# shellcheck source=/dev/null
deps() { (DEPS=''; . "$ALT_TREE/ndk/recipes/$1.sh"; echo " $DEPS ") }

# strace: -k/--stack-trace with libdw of the elfutils recipe (in libdw/ of its package; the static libdw.a also
# needs libelf and zlib)
d=$h/strace; mkdir -p "$d/src"; : > "$d/src/LGPL-2.1-or-later"
out=$(frun strace "$d")
cfg=$(grep '^configure_std ' "$d/calls" 2>/dev/null || :)
case "$out|$cfg|$(deps strace)" in
  *rc=0\|*--with-libdw=/deproot/libdw\ *"libdw_LIBS=-lelf -lz"*"LDFLAGS= -L/deproot/libdw/lib"*\|*" elfutils "*)
    case "$cfg" in
      *--without-libdw*) bad "strace: configure gets --without-libdw as well: $cfg" ;;
      *) ok "strace: configure asks for libdw from the elfutils package (libdw/, with -lelf -lz, -L for every link); DEPS has elfutils" ;;
    esac ;;
  *) bad "strace: no libdw stack tracing: $(echo "$out" | tail -n 2 | tr '\n' ' ') configure: $cfg DEPS:$(deps strace)" ;;
esac

# socat: TLS addresses with the openssl recipe; configure only warns when it cannot use OpenSSL, so build() must
# stop unless config.h defines WITH_OPENSSL
for c in with without; do
  d=$h/socat-$c; mkdir -p "$d/src"
  if [ "$c" = with ]; then echo '#define WITH_OPENSSL 1' > "$d/src/config.h"; else echo '/* #undef WITH_OPENSSL */' > "$d/src/config.h"; fi
  out=$(frun socat "$d")
  cfg=$(grep '^configure_std ' "$d/calls" 2>/dev/null || :)
  case "$c|$out|$cfg|$(deps socat)" in
    with\|*rc=0\|*--enable-openssl*\|*" openssl "*)
      case "$cfg" in
        *--disable-openssl*) bad "socat: configure also gets --disable-openssl: $cfg" ;;
        *) ok "socat: configure asks for OpenSSL (DEPS openssl) and build() goes on when config.h has it" ;;
      esac ;;
    without\|*"did not enable OpenSSL"*rc=[1-9]*) ok "socat: build() stops when configure left OpenSSL out" ;;
    *) bad "socat ($c): $(echo "$out" | tail -n 2 | tr '\n' ' ') configure: $cfg DEPS:$(deps socat)" ;;
  esac
done

# ncat: --ssl with the openssl recipe. nmap.sh configures twice (ncat in a copy of the tree, then nmap and nping,
# which already had OpenSSL): the ncat call is the one with --without-nping
d=$h/nmap; mkdir -p "$d/src/libpcre" "$d/src/libdnet-stripped" "$d/src/liblinear" "$d/src/docs/licenses"
for f in libpcre/LICENCE.md libdnet-stripped/LICENSE liblinear/COPYRIGHT docs/licenses/Lua-license.txt docs/3rd-party-licenses.txt; do
  echo text > "$d/src/$f"
done
out=$(ALT_MKDIR=/system/etc/android-linux-tools/share/nmap frun nmap "$d")
cfg=$(grep '^configure_std .*--without-nping' "$d/calls" 2>/dev/null || :)
case "$out|$cfg" in
  *rc=0\|*--with-openssl=/deproot\ *)
    case "$cfg" in
      *--without-openssl*) bad "ncat: configure also gets --without-openssl: $cfg" ;;
      *) ok "ncat: its configure takes OpenSSL from the private sysroot (--with-openssl=DIR)" ;;
    esac ;;
  *) bad "ncat: no OpenSSL: $(echo "$out" | tail -n 2 | tr '\n' ' ') ncat configure: $cfg" ;;
esac

# ncurses: share/terminfo gets the TERM names of current terminal emulators, and build() stops when the host tic
# (which skips a name terminfo.src lacks without an error) did not write one of them. The stub tic of the made-up
# source logs its -e list and writes every name but $ALT_TIC_SKIP.
for c in all nokitty; do
  # the header links at the end of build() need the installed headers (pkg/include/unctrl.h is the last one)
  d=$h/ncurses-$c; mkdir -p "$d/src/progs" "$d/b/src" "$d/pkg/include"; : > "$d/pkg/include/unctrl.h"
  printf '#!/bin/sh\nexit 0\n' > "$d/src/configure"
  cat > "$d/src/progs/tic" <<'EOF'
#!/bin/sh
while [ "$#" -gt 0 ]; do [ "$1" = -e ] && { shift; l=$1; }; shift; done
echo "tic -e $l" >> "$ALT_CALLS"
for t in $(echo "$l" | tr , ' '); do
  [ "$t" = "${ALT_TIC_SKIP:-}" ] && continue
  c=$(printf %.1s "$t"); mkdir -p "$TERMINFO/$c"; : > "$TERMINFO/$c/$t"
done
EOF
  chmod 755 "$d/src/configure" "$d/src/progs/tic"
  skip=; [ "$c" = nokitty ] && skip=kitty
  out=$(ALT_MKDIR=/usr/lib/pkgconfig ALT_TIC_SKIP=$skip frun ncurses "$d")
  tic=$(grep '^tic ' "$d/calls" 2>/dev/null || :)
  case "$c|$out|$tic" in
    all\|*rc=0\|*,alacritty,*) ok=1
      for t in foot kitty ghostty st-256color wezterm; do
        case ",${tic#tic -e }," in *",$t,"*) ;; *) ok=0 ;; esac
        [ -f "$d/out/data/terminfo/$(printf %.1s "$t")/$t" ] || ok=0
      done
      if [ "$ok" = 1 ]; then ok "ncurses: terminfo for alacritty, foot, kitty, ghostty, st, wezterm"
      else bad "ncurses: entries missing from the tic list or data/terminfo: $tic"; fi ;;
    nokitty\|*"no entry kitty"*rc=[1-9]*) ok "ncurses: build() stops when tic did not write a listed entry" ;;
    *) bad "ncurses ($c): $(echo "$out" | tail -n 2 | tr '\n' ' ') tic: $tic" ;;
  esac
done

# rsync: extended attributes (-X) and zstd/lz4 compression with the libraries of the zstd and lz4 recipes
d=$h/rsync; mkdir -p "$d/src/popt"; : > "$d/src/popt/COPYING"
out=$(frun rsync "$d")
cfg=$(grep '^configure_std ' "$d/calls" 2>/dev/null || :)
case "$out|$cfg|$(deps rsync)" in
  *rc=0\|*--enable-zstd\ --enable-lz4\ *--enable-xattr-support\ *\|*" zstd lz4 "*)
    case "$cfg" in
      *--disable-zstd*|*--disable-lz4*|*--disable-xattr-support*) bad "rsync: configure also gets a --disable of zstd, lz4 or xattrs: $cfg" ;;
      *) ok "rsync: configure asks for xattrs, zstd and lz4 (DEPS zstd lz4)" ;;
    esac ;;
  *) bad "rsync: $(echo "$out" | tail -n 2 | tr '\n' ' ') configure: $cfg DEPS:$(deps rsync)" ;;
esac

# ripgrep: the pcre2 feature (rg -P) with the PCRE2 that pcre2-sys bundles (PCRE2_SYS_STATIC=1), in cargo build
# and in the cargo tree of the licence step; the real alt_source_notices copies the notice of the bundled
# pcre2_compile.c, named relative to the crate
d=$h/ripgrep; mkdir -p "$d/src/crates/core/flags/complete" "$d/sysroot/share/doc/rust/licenses"
printf "# Copyright (c) Example\n# Permission is granted, provided that this notice is kept.\n" > "$d/src/crates/core/flags/complete/rg.zsh"
: > "$d/src/UNLICENSE"
: > "$d/sysroot/share/doc/rust/COPYRIGHT-library.html"
: > "$d/sysroot/share/doc/rust/licenses/MIT.txt"; : > "$d/sysroot/share/doc/rust/licenses/Apache-2.0.txt"
crates='c1@1.0.0 c2@1.0.0 c3@1.0.0 c4@1.0.0 c5@1.0.0 pcre2-sys@0.2.10'
for c in $crates; do
  k="$d/dl/cargo-home/registry/src/index/${c%@*}-${c#*@}"; mkdir -p "$k"; echo MIT > "$k/LICENSE-MIT"
done
mkdir -p "$d/dl/cargo-home/registry/src/index/pcre2-sys-0.2.10/upstream/src"
for f in compile match; do
  printf '/* Copyright (c) 2016 Example University\nRedistribution and use in source and binary forms are permitted. */\n' \
    > "$d/dl/cargo-home/registry/src/index/pcre2-sys-0.2.10/upstream/src/pcre2_$f.c"
done
out=$(ALT_CRATES=$crates ALT_SYSROOT=$d/sysroot REAL_NOTICES=1 frun ripgrep "$d")
case "$out|$(grep '^cargo build ' "$d/calls" 2>/dev/null)|$(grep '^cargo tree ' "$d/calls" 2>/dev/null)" in
  *rc=0\|*"--features pcre2 PCRE2_SYS_STATIC=1"*\|*--features\ pcre2*)
    # identical notices share one "== file file" line: both names relative to the crate
    if grep -qx '== pcre2-sys-0.2.10/upstream/src/pcre2_compile.c pcre2-sys-0.2.10/upstream/src/pcre2_match.c' \
         "$d/src/LICENSE.pcre2-source-notices" &&
       ! grep -q "$d" "$d/src/LICENSE.pcre2-source-notices"; then
      ok "ripgrep: cargo builds the pcre2 feature with the bundled PCRE2; its notice is collected"
    else bad "ripgrep: PCRE2 notice: $(tr '\n' ' ' < "$d/src/LICENSE.pcre2-source-notices" 2>&1)"; fi ;;
  *) bad "ripgrep: $(echo "$out" | tail -n 2 | tr '\n' ' ') cargo: $(grep '^cargo ' "$d/calls" 2>/dev/null | tr '\n' ' ')" ;;
esac

# sqlite: the sqlite3 shell with libedit line editing (HAVE_EDITLINE, -ledit and the ncurses it needs); sqldiff and
# sqlite3_rsync stay as they were. The C compiler is a stub that logs its arguments; the source zip is a fixture.
d=$h/sqlite; z=$h/sqlite-zip/sqlite-src-3550000; mkdir -p "$d/src" "$d/dl" "$h/bin-cc" "$z/tool" "$z/ext/misc"
for f in tool/sqldiff.c tool/sqlite3_rsync.c ext/misc/sqlite3_stdio.h ext/misc/sqlite3_stdio.c LICENSE.md; do : > "$z/$f"; done
(cd "$h/sqlite-zip" && zip -q -r "$d/dl/sqlite-src-3550000.zip" sqlite-src-3550000)
# shellcheck disable=SC2016  # the stub expands $* and $ALT_CALLS when it runs
printf '#!/bin/sh\necho "cc $*" >> "$ALT_CALLS"\n' > "$h/bin-cc/cc"; chmod 755 "$h/bin-cc/cc"
out=$(PATH="$h/bin-cc:$PATH" frun sqlite "$d")
shell=$(grep '^cc .* shell\.c ' "$d/calls" 2>/dev/null || :)
tools=$(grep -E '^cc .*(sqldiff|sqlite3_rsync)\.c ' "$d/calls" 2>/dev/null || :)
case "$out|$shell|$(deps sqlite)" in
  *rc=0\|*-DHAVE_EDITLINE=1*-ledit\ -lncurses*\|*" libedit "*)
    case "$tools" in
      *-ledit*|*HAVE_EDITLINE*) bad "sqlite: sqldiff or sqlite3_rsync also gets libedit: $tools" ;;
      *) ok "sqlite: the sqlite3 shell is built with libedit (DEPS libedit), sqldiff and sqlite3_rsync without" ;;
    esac ;;
  *) bad "sqlite: $(echo "$out" | tail -n 2 | tr '\n' ' ') shell: $shell DEPS:$(deps sqlite)" ;;
esac

# libedit: configure gets HAVE_WCSDUP (wcsdup.c tests it before including config.h: a second wcsdup next to bionic's)
d=$h/libedit; mkdir -p "$d/src/src"
for f in chartype.c eln.c filecomplete.c literal.c readline.c read.h reallocarr.c vis.c; do : > "$d/src/src/$f"; done
out=$(ALT_MKDIR=/usr/lib frun libedit "$d")
cfg=$(grep '^configure_std ' "$d/calls" 2>/dev/null || :)
case "$out|$cfg|$(deps libedit)" in
  *rc=0\|*CFLAGS=*-DHAVE_WCSDUP=1*\|*" ncurses "*) ok "libedit: configure gets -DHAVE_WCSDUP=1 (no second wcsdup); DEPS ncurses" ;;
  *) bad "libedit: $(echo "$out" | tail -n 2 | tr '\n' ' ') configure: $cfg DEPS:$(deps libedit)" ;;
esac

rm -rf "$h"
[ "$FAILS" -eq 0 ]
