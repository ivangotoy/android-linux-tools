# Recipe build() functions (ndk/recipes/*.sh) run under `bash -eo pipefail` (ndk/build.sh): a check in them must
# stop the build when it fails.
. "$ALT_TESTS/lib.sh"
# bash -e ignores the status of a negated command (`! grep ...`) and of every command of an && list but the last
# (`[ A ] && [ B ]` goes on when A fails): no recipe may use either as a check statement
hits=$(grep -n -E '^[[:space:]]*! |^[[:space:]]*\[[^|]*\][[:space:]]*&&[[:space:]]*\[[^|]*\][[:space:]]*$' "$ALT_TREE"/ndk/recipes/*.sh |
       sed "s|^$ALT_TREE/||")
if [ -z "$hits" ]; then
  ok "recipes: no check written as a negated command or an && list (bash -e ignores both)"
else
  bad "recipes: checks that bash -e ignores: $(echo "$hits" | tr '\n' ' ')"
fi

# every patch says where it comes from (README: each header cites its source): a `Source:` line before the diff
nosrc=$(for p in "$ALT_TREE"/ndk/patches/*/*.patch; do
          sed -n '/^--- /q;/^diff /q;p' "$p" | grep -q '^Source:' || echo "${p#"$ALT_TREE"/}"
        done)
if [ -z "$nosrc" ]; then ok "patches: every header has a Source: line"; else bad "patches without a Source: line: $nosrc"; fi

# licence collection of the linked components (crates, Go modules, rizin subprojects): a component that yields no
# licence file stops the recipe, naming it; components on a recipe's commented exception list are let through.
# Each helper runs on made-up components in a scratch dir, once with all licences present, once with one missing.
h=$(alt_scratch)
mkdir -p "$h/bin"
# cargo stand-in for `cargo tree ... --format '{p}|{l}'`: the crates in $ALT_CRATES
printf '#!/bin/sh\nfor c in $ALT_CRATES; do echo "$c v1.0.0|MIT"; done\n' > "$h/bin/cargo"
chmod 755 "$h/bin/cargo"
# lic_run NAME SCRIPT: run SCRIPT (bash -e, the recipe sourced) in $h/NAME; prints rc and the output
lic_run() {
  (cd "$h/$1" && PATH="$h/bin:$PATH" bash -eo pipefail -c "$2" 2>&1; echo "rc=$?")
}
for r in tealdeer fd ripgrep; do
  for c in all missing; do
    d="$h/$r-$c"; mkdir -p "$d/cargo/registry/src/index"
    for k in c1 c2 c3 c4 c5 c6 c7; do
      mkdir -p "$d/cargo/registry/src/index/$k-1.0.0"
      [ "$c:$k" = missing:c4 ] || echo MIT > "$d/cargo/registry/src/index/$k-1.0.0/LICENSE-MIT"
    done
    out=$(lic_run "$r-$c" "export ALT_CRATES='c1 c2 c3 c4 c5 c6 c7'; CARGO_HOME=$d/cargo; . '$ALT_TREE/ndk/recipes/$r.sh'; alt_crate_licenses")
    case "$c:$out" in
      all:*rc=0) if [ -f "$d/LICENSE.crate-c4-1.0.0-LICENSE-MIT" ]; then ok "$r: every crate's licence copied"; else bad "$r: licences not copied"; fi ;;
      missing:*"no licence file for crate c4 1.0.0"*rc=[1-9]*) ok "$r: a crate without a licence file stops the recipe" ;;
      *) bad "$r ($c): $(echo "$out" | tail -n 2 | tr '\n' ' ')" ;;
    esac
  done
done
for r in fzf ecapture age; do
  for c in all missing elibpcap; do
    case "$r:$c" in fzf:elibpcap|age:elibpcap) continue ;; esac
    d="$h/$r-$c"; mkdir -p "$d/m1" "$d/m2" "$d/elibpcap"
    echo MIT > "$d/m1/LICENSE"
    [ "$c" = missing ] || echo MIT > "$d/m2/COPYING"
    printf 'example.org/m1 v1.0.0 %s\nexample.org/m2 v1.0.0 %s\n' "$d/m1" "$d/m2" > "$d/alt-go-modules.txt"
    [ "$c" = elibpcap ] && echo "github.com/jschwinger233/elibpcap v1.1.0 $d/elibpcap" >> "$d/alt-go-modules.txt"
    out=$(lic_run "$r-$c" ". '$ALT_TREE/ndk/recipes/$r.sh'; alt_go_licenses")
    case "$c:$out" in
      all:*rc=0) if [ -f "$d/LICENSE.go-example.org_m2-COPYING" ]; then ok "$r: every Go module's licence copied"; else bad "$r: Go licences not copied"; fi ;;
      missing:*"no licence file for Go module example.org/m2 v1.0.0"*rc=[1-9]*) ok "$r: a Go module without a licence file stops the recipe" ;;
      elibpcap:*rc=0) if [ -s "$d/LICENSE.go-github.com_jschwinger233_elibpcap-NO-LICENCE-DECLARED.txt" ]; then
                         ok "$r: elibpcap (listed: declares no licence) gets its note, the recipe goes on"
                       else bad "$r: no elibpcap note"; fi ;;
      *) bad "$r Go ($c): $(echo "$out" | tail -n 2 | tr '\n' ' ')" ;;
    esac
  done
done
for c in all missing; do
  d="$h/rizin-$c"; s="$d/subprojects"
  mkdir -p "$d/alt-build/meson-info" "$s/zlib-1.3.2" "$s/capstone-next/LICENSES" "$s/libmspack/libmspack" "$s/zydis/amalgamated-dist" "$s/rzar" "$s/nettle" "$s/blake2" "$s/lz4-1.10.0/lib"
  echo 'directory = zlib-1.3.2' > "$s/zlib.wrap"
  echo 'directory = lz4-1.10.0' > "$s/lz4.wrap"
  echo 'see lib/LICENSE' > "$s/lz4-1.10.0/LICENSE"; echo bsd2 > "$s/lz4-1.10.0/lib/LICENSE"
  echo zlib > "$s/zlib-1.3.2/LICENSE"; echo bsd > "$s/capstone-next/LICENSES/LICENSE.TXT"; echo lgpl > "$s/libmspack/libmspack/COPYING.LIB"
  printf '%s\n' '/****' '  Zyan Disassembler Library (Zydis)' ' * Permission is hereby granted, free of charge' ' * SOFTWARE.' '****/' > "$s/zydis/amalgamated-dist/Zydis.c"
  [ "$c" = missing ] || echo cc0 > "$s/blake2/COPYING"
  python3 -I -c 'import json,sys; json.dump({"subprojects": [{"name": n} for n in sys.argv[2:]]}, open(sys.argv[1], "w"))' \
    "$d/alt-build/meson-info/intro-projectinfo.json" zlib capstone-next libmspack zydis rzar nettle blake2 lz4 zlib zlib zlib
  out=$(lic_run "rizin-$c" ". '$ALT_TREE/ndk/recipes/rizin.sh'; alt_subproject_licenses")
  case "$c:$out" in
    all:*rc=0) if [ -f "$d/LICENSE.subproject-capstone-next-LICENSES_LICENSE.TXT" ] && [ -f "$d/LICENSE.subproject-libmspack-COPYING.LIB" ] &&
                  grep -q 'Permission is hereby granted' "$d/LICENSE.subproject-zydis-Zydis.c-header" && [ -f "$d/LICENSE.subproject-zlib-1.3.2-LICENSE" ] &&
                  [ "$(cat "$d/LICENSE.subproject-lz4-1.10.0-lib_LICENSE" 2>/dev/null)" = bsd2 ]; then
                 ok "rizin: subproject texts copied (LICENSES/, libmspack COPYING.LIB, zydis header, lz4 lib/LICENSE, .wrap directory)"
               else bad "rizin: subproject texts missing: $(cd "$d" && ls LICENSE.* 2>/dev/null | tr '\n' ' ')"; fi ;;
    missing:*"no licence text for rizin subproject blake2"*rc=[1-9]*) ok "rizin: a subproject without a licence text stops the recipe" ;;
    *) bad "rizin ($c): $(echo "$out" | tail -n 2 | tr '\n' ' ')" ;;
  esac
done
# alt_source_notices (dropbear, e2fsprogs, zsh): the copyright and permission comment blocks of the listed files, each
# under "== FILE"; a listed file without one stops the recipe, naming it. Made-up files: a BSD-style block after a
# plain comment, a one-line MIT-style block, a file with only a plain comment.
for r in dropbear e2fsprogs zsh; do
  for c in all missing; do
    d="$h/notices-$r-$c"; mkdir -p "$d"
    printf '%s\n' '/* first comment, no notice */' '/*' ' * Copyright (c) 2001 Example Author' \
      ' * Redistribution and use in source and binary forms are permitted.' ' */' 'int a;' > "$d/a.c"
    printf '%s\n' '/* Copyright 1990 Example Board. Permission to use is granted. */' 'int b;' > "$d/b.h"
    printf '%s\n' '/* plain comment */' 'int c;' > "$d/c.c"
    files="a.c b.h"; [ "$c" = all ] || files="a.c c.c b.h"
    out=$(lic_run "notices-$r-$c" ". '$ALT_TREE/ndk/recipes/$r.sh'; alt_source_notices LICENSE.source-notices $files")
    case "$c:$out" in
      all:*rc=0) if grep -q '^== a.c$' "$d/LICENSE.source-notices" && grep -q 'Example Author' "$d/LICENSE.source-notices" &&
                    grep -q '^== b.h$' "$d/LICENSE.source-notices" && ! grep -q 'first comment' "$d/LICENSE.source-notices"; then
                   ok "$r: header notices of the listed files collected"
                 else bad "$r: header notices: $(tr '\n' ' ' < "$d/LICENSE.source-notices")"; fi ;;
      missing:*"no copyright and permission notice in c.c"*rc=[1-9]*) ok "$r: a listed file without a notice stops the recipe" ;;
      *) bad "$r notices ($c): $(echo "$out" | tail -n 2 | tr '\n' ' ')" ;;
    esac
  done
done
rm -rf "$h"

# zip, unzip: Debian's patch series is applied in a loop over debian/patches/series; a missing or empty series
# must stop the build, not give Info-ZIP without the patches. build() runs with its commands stubbed (tar, patch,
# make, the configure script, install_bin) in a source dir that has the series and the files build() reads.
h=$(alt_scratch)
for r in zip unzip; do
  for c in empty one; do
    d="$h/$r-$c"
    mkdir -p "$d/debian/patches"
    case "$c" in empty) : > "$d/debian/patches/series" ;; one) echo 01-fix.patch > "$d/debian/patches/series" ;; esac
    : > "$d/debian/patches/01-fix.patch"
    echo '-DUNIX -DUNICODE_SUPPORT' > "$d/flags"
    echo copyright > "$d/debian/copyright"
    out=$(bash -eo pipefail -c 'DL=/nonexistent CC=cc CFLAGS= CPPFLAGS= LDFLAGS= JOBS=1
      tar() { :; }; patch() { echo "patched"; }; sh() { :; }; make() { :; }; install_bin() { :; }
      . "$1"; cd "$2"; build' _ "$ALT_TREE/ndk/recipes/$r.sh" "$d" 2>&1)
    rc=$?
    case "$c:$rc" in
      empty:0) bad "$r: build() went on with an empty debian/patches/series" ;;
      empty:*) ok "$r: an empty debian/patches/series stops build() (rc=$rc)" ;;
      one:0) if [ "$out" = patched ]; then ok "$r: build() applies the listed patch"; else bad "$r: listed patch not applied: $out"; fi ;;
      one:*) bad "$r: build() with a one-patch series failed (rc=$rc): $(echo "$out" | tail -n 2 | tr '\n' ' ')" ;;
    esac
  done
done
rm -rf "$h"
[ "$FAILS" -eq 0 ]
