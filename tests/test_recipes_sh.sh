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
h=$(alt_scratch) || exit 2
mkdir -p "$h/bin"
# cargo stand-in for `cargo tree ... --format '{p}|{l}'`: the crates in $ALT_CRATES
printf '#!/bin/sh\nfor c in $ALT_CRATES; do echo "$c v1.0.0|MIT"; done\n' > "$h/bin/cargo"
chmod 755 "$h/bin/cargo"
# lic_run NAME SCRIPT: run SCRIPT (bash -e, the recipe sourced) in $h/NAME; prints rc and the output
lic_run() {
  (cd "$h/$1" && PATH="$h/bin:$PATH" bash -eo pipefail -c "$2" 2>&1; echo "rc=$?")
}
# ripgrep (pcre2 feature) also needs the crate pcre2-sys, whose bundled PCRE2 notice (upstream/src/pcre2_compile.c,
# read by the real alt_source_notices of env.sh) goes to LICENSE.pcre2-source-notices; case nopcre: no pcre2-sys
for r in tealdeer fd ripgrep; do
  for c in all missing nopcre; do
    [ "$r:$c" = tealdeer:nopcre ] || [ "$r:$c" = fd:nopcre ] && continue
    d="$h/$r-$c"; mkdir -p "$d/cargo/registry/src/index"
    crates='c1 c2 c3 c4 c5 c6 c7'
    [ "$r" = ripgrep ] && [ "$c" != nopcre ] && crates="$crates pcre2-sys"
    for k in $crates; do
      mkdir -p "$d/cargo/registry/src/index/$k-1.0.0"
      [ "$c:$k" = missing:c4 ] || echo MIT > "$d/cargo/registry/src/index/$k-1.0.0/LICENSE-MIT"
    done
    mkdir -p "$d/cargo/registry/src/index/pcre2-sys-1.0.0/upstream/src"
    for f in compile match; do
      printf '/* Copyright (c) 2016 Example University\nRedistribution and use in source and binary forms are permitted. */\n' \
        > "$d/cargo/registry/src/index/pcre2-sys-1.0.0/upstream/src/pcre2_$f.c"
    done
    out=$(lic_run "$r-$c" "export ALT_CRATES='$crates'; CARGO_HOME=$d/cargo; eval \"\$(sed -n '/^alt_source_notices() {\$/,/^}\$/p' '$ALT_TREE/ndk/lib/env.sh')\"; . '$ALT_TREE/ndk/recipes/$r.sh'; alt_crate_licenses")
    case "$c:$out" in
      all:*rc=0)
        if [ ! -f "$d/LICENSE.crate-c4-1.0.0-LICENSE-MIT" ]; then bad "$r: licences not copied"
        elif [ "$r" = ripgrep ] && ! grep -q 'Example University' "$d/LICENSE.pcre2-source-notices" 2>/dev/null; then bad "$r: no PCRE2 notice"
        else ok "$r: every crate's licence copied"; fi ;;
      missing:*"no licence file for crate c4 1.0.0"*rc=[1-9]*) ok "$r: a crate without a licence file stops the recipe" ;;
      nopcre:*"no PCRE2 notice"*rc=[1-9]*) ok "$r: without pcre2-sys in cargo tree the recipe stops" ;;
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
# alt_source_notices (ndk/lib/env.sh): the licence notices of the listed files into OUT. Made-up files: a BSD-style
# block after a plain comment (a.c), the same block in a second file (c.c: written once, under both names), an
# SPDX-only header (b.c), a # run (d.zsh), an MIT block plus an SPDX copyright block (f.c: both kept); a file with only a plain comment, a missing file, and a missing file in a
# subshell under bash -e each stop the build, naming the file.
d="$h/notices"; mkdir -p "$d"
printf '%s\n' '/* first comment, no notice */' '/*' ' * Copyright (c) 2001 Example Author' \
  ' * Redistribution and use in source and binary forms are permitted.' ' */' 'int a;' > "$d/a.c"
printf '%s\n' '/*' ' * Copyright (c) 2001 Example Author' ' * Redistribution and use in source and binary forms are permitted.' \
  ' */' 'int c;' > "$d/c.c"
printf '%s\n' '// SPDX-FileCopyrightText: 2020 Example Board' '// SPDX-License-Identifier: MIT' 'int b;' > "$d/b.c"
printf '%s\n' '# Copyright 2011 Example Shell' '# Permission to use is granted.' 'x=1' > "$d/d.zsh"
printf '%s\n' '/* plain comment */' 'int e;' > "$d/e.c"
printf '%s\n' '/*' ' * Copyright (c) 2024 Example Vendor' ' * Permission is hereby granted, free of charge.' ' */' \
  '/*' ' * SPDX-FileCopyrightText: 2024 Example Contributors' ' * SPDX-License-Identifier: MIT' ' */' 'int f;' > "$d/f.c"
for c in all plain absent subshell; do
  case $c in
    all) call="alt_source_notices LICENSE.n a.c b.c c.c d.zsh f.c" ;;
    plain) call="alt_source_notices LICENSE.n a.c e.c b.c" ;;
    absent) call="alt_source_notices LICENSE.n a.c gone.c" ;;
    subshell) call="(alt_source_notices LICENSE.n gone.c); echo still-running" ;;
  esac
  out=$(lic_run notices ". '$ALT_TREE/ndk/lib/env.sh'; $call")
  case "$c:$out" in
    all:*rc=0) if [ "$(grep -c '^== ' "$d/LICENSE.n")" = 4 ] && grep -qx '== a.c c.c' "$d/LICENSE.n" &&
                  grep -q 'SPDX-License-Identifier: MIT' "$d/LICENSE.n" && grep -q 'Example Shell' "$d/LICENSE.n" &&
                  grep -q 'Example Vendor' "$d/LICENSE.n" && grep -q 'Example Contributors' "$d/LICENSE.n" &&
                  ! grep -q 'first comment' "$d/LICENSE.n"; then
                 ok "alt_source_notices: notices collected (an identical one once, SPDX-only header, SPDX copyright block, # run)"
               else bad "alt_source_notices: $(tr '\n' ' ' < "$d/LICENSE.n")"; fi ;;
    plain:*"no copyright and licence notice in e.c"*rc=[1-9]*) ok "alt_source_notices: a listed file without a notice stops the build" ;;
    absent:*"no file gone.c"*rc=[1-9]*) ok "alt_source_notices: a missing listed file stops the build" ;;
    subshell:*still-running*) bad "alt_source_notices: the build went on after a failed call in a subshell" ;;
    subshell:*"no file gone.c"*rc=[1-9]*) ok "alt_source_notices: a failed call in a subshell stops the build" ;;
    *) bad "alt_source_notices ($c): $(echo "$out" | tail -n 2 | tr '\n' ' ')" ;;
  esac
done
# every recipe that calls alt_source_notices uses the one in env.sh (no copy of its own) and writes a LICENSE.* file
# in the source top, the only place ndk/build.sh collects it from, once per file (a second call would overwrite it)
users=$(grep -l 'alt_source_notices ' "$ALT_TREE"/ndk/recipes/*.sh)
bad_users=
for f in $users; do
  r=$(basename "$f" .sh)
  grep -q '^alt_source_notices()' "$f" && bad_users="$bad_users $r(own copy)"
  grep -E '^\s*alt_source_notices ' "$f" | grep -qvE '^\s*alt_source_notices LICENSE\.[A-Za-z0-9._-]+ ' && bad_users="$bad_users $r(output)"
  [ -n "$(grep -oE '^\s*alt_source_notices LICENSE\.[A-Za-z0-9._-]+' "$f" | awk '{print $2}' | sort | uniq -d)" ] &&
    bad_users="$bad_users $r(two calls, one file)"
done
if [ -n "$users" ] && [ -z "$bad_users" ]; then
  ok "alt_source_notices: the $(echo "$users" | wc -w) recipes that call it use env.sh's and write each LICENSE.* once"
else bad "alt_source_notices users:${bad_users:- none found}"; fi
# ndk/REFERENCES.md "Header notices of compiled files": one table row per recipe that calls alt_source_notices, and
# its "Files listed" count is the number of files the call lists
rows=$(python3 -I - "$ALT_TREE" <<'PY'
import os, re, sys
tree = sys.argv[1]
calls = {}
for f in sorted(os.listdir(os.path.join(tree, 'ndk', 'recipes'))):
    s = open(os.path.join(tree, 'ndk', 'recipes', f)).read().replace('\\\n', ' ')
    for line in s.splitlines():
        m = re.match(r'\s*alt_source_notices\s+\S+\s+(.*)$', line)
        if m:
            calls[f[:-3]] = calls.get(f[:-3], 0) + len(m.group(1).split())
ref = open(os.path.join(tree, 'ndk', 'REFERENCES.md')).read()
sec = ref.split('### Header notices of compiled files', 1)[1].split('\n### ', 1)[0]
table = {m.group(1): int(m.group(2)) for m in re.finditer(r'^\| ([a-z0-9_-]+) \| (\d+) \|', sec, re.M)}
for r in sorted(set(calls) | set(table)):
    if calls.get(r) != table.get(r):
        print('%s(list %s, table %s)' % (r, calls.get(r, 'none'), table.get(r, 'none')))
PY
) || rows="python step failed: $rows"
if [ -z "$rows" ]; then
  ok "REFERENCES.md header-notice table: one row per alt_source_notices recipe, with its file count"
else bad "REFERENCES.md header-notice table differs from the recipes: $(echo "$rows" | tr '\n' ' ')"; fi
# the header-notice lists hold the files whose notices the linked code carries (liburcu's Boehm-GC uatomic headers,
# tcpdump's print-rx.c, ldns' rbtree and its NLnet Labs headers, nmap's nbase_misc.c) and not files that no shipped program links: rizin's sdb diff.c and zstd threading.h,
# util-linux's libuuid parse.c, dropbear's objects that compile empty, zsh's openssh_bsd_setres_id.c and e2fsprogs'
# com_right.c; liburcu also ships the Boehm-GC text
lists=$(python3 -I - "$ALT_TREE" <<'PY'
import os, re, sys
tree = sys.argv[1]
want = {'ldns': ['ldns/duration.h', 'ldns/radix.h', 'ldns/rbtree.h', 'rbtree.c'],
        'liburcu': ['include/urcu/uatomic/aarch64.h', 'include/urcu/uatomic/generic.h'],
        'nmap': ['nbase/nbase_misc.c'],
        'tcpdump': ['print-rx.c']}
drop = {'rizin': ['librz/util/sdb/src/diff.c', 'subprojects/zstd-1.5.7/lib/common/threading.h'],
        'util-linux': ['libuuid/src/parse.c'],
        'dropbear': ['src/progressmeter.c', 'src/fake-rfc2553.c', 'src/svr-authpam.c', 'src/gcm.c', 'src/cli-readconf.c'],
        'zsh': ['Src/openssh_bsd_setres_id.c'], 'e2fsprogs': ['lib/et/com_right.c']}
for r in sorted(set(want) | set(drop)):
    s = open(os.path.join(tree, 'ndk', 'recipes', r + '.sh')).read().replace('\\\n', ' ')
    files = set()
    for line in s.splitlines():
        m = re.match(r'\s*alt_source_notices\s+\S+\s+(.*)$', line)
        if m:
            files.update(m.group(1).split())
    for f in want.get(r, []):
        if f not in files:
            print('%s(lacks %s)' % (r, f))
    for f in drop.get(r, []):
        if f in files:
            print('%s(lists %s)' % (r, f))
    if r == 'liburcu' and not re.search(r'^\s*cp LICENSES/LicenseRef-Boehm-GC\.txt LICENSE\.LicenseRef-Boehm-GC\.txt$', s, re.M):
        print('liburcu(no LicenseRef-Boehm-GC text)')
PY
) || lists="python step failed: $lists"
if [ -z "$lists" ]; then
  ok "header-notice lists: linked notices listed (liburcu uatomic, tcpdump print-rx.c), unlinked files not"
else bad "header-notice lists: $(echo "$lists" | tr '\n' ' ')"; fi
rm -rf "$h"

# multi-call programs: the other names of fsck.f2fs, mksquashfs, unsquashfs, mount.nfs and git-remote-http are
# install_link names (shipped once, hardlinked by customize.sh), never a second install_bin copy, and every
# install_link target is a program the same recipe installs with install_bin before
ml=$(python3 -I - "$ALT_TREE" <<'PY'
import os, re, sys
tree = sys.argv[1]
want = {'f2fs-tools': {'dump.f2fs': 'fsck.f2fs', 'resize.f2fs': 'fsck.f2fs', 'sload.f2fs': 'fsck.f2fs'},
        'squashfs-tools': {'sqfstar': 'mksquashfs', 'sqfscat': 'unsquashfs'},
        'nfs-utils': {'mount.nfs4': 'mount.nfs', 'umount.nfs': 'mount.nfs', 'umount.nfs4': 'mount.nfs'},
        'git': {'git-remote-https': 'git-remote-http'}}
out = []
for f in sorted(os.listdir(os.path.join(tree, 'ndk', 'recipes'))):
    r = f[:-3]
    body = open(os.path.join(tree, 'ndk', 'recipes', f)).read()
    links, bins = {}, []
    for line in body.splitlines():
        m = re.match(r'\s*install_link (\S+) (\S+)\s*$', line)
        if m:
            if m.group(1) not in bins:
                out.append('%s: %s before install_bin of %s' % (r, m.group(2), m.group(1)))
            links[m.group(2)] = m.group(1)
        m = re.match(r'\s*install_bin \S+ (\S+)\s*$', line)
        if m:
            bins.append(m.group(1))
    if links != want.get(r, {}):
        out.append('%s: links %s' % (r, links))
    out += ['%s: %s is also an install_bin copy' % (r, n) for n in links if n in bins]
print('\n'.join(out))
PY
) || ml="python step failed: $ml"
if [ -z "$ml" ]; then ok "multi-call programs: the 9 other names are install_link names of an installed target, no second copy"
else bad "multi-call recipes: $(echo "$ml" | tr '\n' ' ')"; fi

# ndk/REFERENCES.md e2fsprogs "Chosen approach" names every program the recipe installs (install_bin)
e2=$(python3 -I - "$ALT_TREE" <<'PY'
import os, re, sys
tree = sys.argv[1]
r = open(os.path.join(tree, 'ndk', 'recipes', 'e2fsprogs.sh')).read()
progs = set(re.findall(r'install_bin \S+ (\w+)', r))
for loop in re.findall(r'for p in ([\w ]+); do install_bin', r):
    progs.update(loop.split())
ref = open(os.path.join(tree, 'ndk', 'REFERENCES.md')).read()
sec = re.search(r'^### e2fsprogs .*?(?=^### )', ref, re.S | re.M).group(0)
ch = sec[sec.index('Chosen approach'):]
print(' '.join(sorted(p for p in progs if '`%s`' % p not in ch)) or ('none-of-%d' % len(progs)))
PY
)
if [ "$e2" = none-of-8 ]; then ok "REFERENCES.md e2fsprogs names all 8 programs the recipe installs"
else bad "REFERENCES.md e2fsprogs build notes miss: $e2"; fi

# iftop 0004: the cancel it skips (iftop.c pthread_cancel(thread)) is of the packet_loop thread made at iftop.c:822;
# the resolver threads are other, local threads (resolver.c): the header, the patch comment and REFERENCES.md say so
p2=$(grep -c 'resolver thread' "$ALT_TREE/ndk/patches/iftop/0004-no-pthread_cancel-on-bionic.patch")
p2r=$(grep -c 'packet capture thread' "$ALT_TREE/ndk/patches/iftop/0004-no-pthread_cancel-on-bionic.patch")
r2=$(sed -n '/^### iftop/,/^### /p' "$ALT_TREE/ndk/REFERENCES.md" | grep -c 'cancel of the$\|packet capture thread, `packet_loop`')
if [ "$p2" = 0 ] && [ "$p2r" = 2 ] && [ "$r2" = 2 ]; then ok "iftop 0004 names the cancelled thread as packet_loop (patch header, comment, REFERENCES.md)"
else bad "iftop 0004 thread name: 'resolver thread' x$p2, 'packet capture thread' x$p2r in the patch, REFERENCES.md x$r2"; fi
# REFERENCES.md quotes the configure_std flags of ncurses and nfs-utils: every --flag the recipe passes is in the
# quoted options of its section (backtick spans outside the survey tables; a table row naming another build's flag
# does not count). The python step must succeed: a missing section is a failure, not an empty result.
d1=$(python3 -I - "$ALT_TREE" <<'PY'
import os, re, sys
tree = sys.argv[1]
ref = open(os.path.join(tree, 'ndk', 'REFERENCES.md')).read()
for r, head in (('ncurses', r'^### ncurses '), ('nfs-utils', r'^### libtirpc [^\n]* and nfs-utils ')):
    s = open(os.path.join(tree, 'ndk', 'recipes', r + '.sh')).read().replace('\\\n', ' ')
    flags = set()
    for line in s.splitlines():
        if line.lstrip().startswith('#'):
            continue
        m = re.search(r'configure_std (.*)', line)
        if m:
            flags.update(f.split('=')[0] for f in m.group(1).split() if f.startswith('--'))
    m = re.search(head, ref, re.M)
    if not m or not flags:
        print('%s: section or flags not found' % r)
        continue
    j = ref.find('\n### ', m.start() + 1)
    sec = '\n'.join(l for l in ref[m.start():j if j > 0 else None].splitlines() if not l.startswith('|'))
    quoted = {t.split('=')[0] for sp in re.findall(r'`([^`]*)`', sec, re.S) for t in sp.split() if t.startswith('--')}
    miss = sorted(flags - quoted)
    if miss:
        print('%s: %s' % (r, ' '.join(miss)))
PY
) || d1="python step failed: $d1"
if [ -z "$d1" ]; then ok "REFERENCES.md ncurses and nfs-utils configure quotes name every configure_std flag of the recipes"
else bad "REFERENCES.md configure quotes miss: $(echo "$d1" | tr '\n' ' ')"; fi
# cifs-utils and util-linux compile code from musl (their patches 0001): both pin the musl release tarball and
# ship its COPYRIGHT (holder line and MIT terms) as LICENSE.musl-COPYRIGHT
mu=$(for r in cifs-utils util-linux; do
  f="$ALT_TREE/ndk/recipes/$r.sh"
  grep -qF 'https://musl.libc.org/releases/musl-1.2.5.tar.gz a9a118bbe84d8764da0ea0d28b3ab3fae8477fc7e4085d90102b8596fc7c75e4' "$f" &&
    grep -qF 'tar -xzOf "$DL/musl-1.2.5.tar.gz" musl-1.2.5/COPYRIGHT > LICENSE.musl-COPYRIGHT' "$f" || echo "$r"
done)
# only util-linux has a notice-table row (cifs-utils lists no header notices)
grep -q "^| util-linux | [0-9]* | .* | .*LICENSE.musl-COPYRIGHT" "$ALT_TREE/ndk/REFERENCES.md" || mu="$mu util-linux(table row)"
if [ -z "$mu" ]; then ok "musl COPYRIGHT shipped for the musl-derived code of cifs-utils and util-linux"
else bad "musl COPYRIGHT not shipped by: $(echo "$mu" | tr '\n' ' ')"; fi

# licence fields: the identifiers of linked code that the recipes must name (REFERENCES.md "Header notices of
# compiled files", licence field rules)
fld=$(python3 -I - "$ALT_TREE" <<'PY'
import os, re, shlex, sys
tree = sys.argv[1]
fields = {'cifs-utils': ['MIT'], 'ldns': ['BSD-2-Clause'], 'ncdu': ['Zlib'], 'rizin': ['Zlib', 'CC-PDDC'], 'rsync': ['Zlib']}
for r, ids in sorted(fields.items()):
    s = open(os.path.join(tree, 'ndk', 'recipes', r + '.sh')).read()
    m = re.search(r'^LICENSE=(.*)$', s, re.M)
    have = set(re.findall(r'[A-Za-z0-9.+-]+', shlex.split(m.group(1))[0])) if m else set()
    miss = [i for i in ids if i not in have]
    if miss:
        print('%s(%s)' % (r, ' '.join(miss)))
    ref = open(os.path.join(tree, 'ndk', 'REFERENCES.md')).read()
    row = re.search(r'^\| %s \| \d+ \| ([^|]*) \|' % re.escape(r), ref, re.M)
    # only recipes with header notices have a table row
    tmiss = [i for i in ids if row and i not in re.findall(r'[A-Za-z0-9.+-]+', row.group(1))]
    if not row and 'alt_source_notices' in s:
        tmiss = ['no table row']
    if tmiss:
        print('%s(table row: %s)' % (r, ' '.join(tmiss)))
PY
) || fld="python step failed: $fld"
if [ -z "$fld" ]; then ok "licence fields name the licences of the linked code the test lists"
else bad "licence fields lack: $(echo "$fld" | tr '\n' ' ')"; fi

# REFERENCES.md quoted build lines carry these recipe options: htop's two cache answers, wg-quick's (and so
# awg-quick's) -D_GNU_SOURCE, libuv's -DBUILD_TESTING=OFF, lldb-server's llvm-min-tblgen and vim's empty
# vim_cv_uname_r_output= (outside the survey tables; each option must still be in its recipe)
d2=$(python3 -I - "$ALT_TREE" <<'PY'
import os, re, sys
tree = sys.argv[1]
ref = open(os.path.join(tree, 'ndk', 'REFERENCES.md')).read()
want = [('htop', r'^### htop ', ['ac_cv_header_execinfo_h=no', 'ac_cv_search_backtrace=no']),
        ('wireguard-tools', r'^### wireguard-tools ', ['-D_GNU_SOURCE']),
        ('libuv', r'^### libuv ', ['-DBUILD_TESTING=OFF']),
        ('lldb-server', r'^### lldb-server ', ['llvm-min-tblgen']),
        ('vim', r'^### Vim ', ['vim_cv_uname_r_output='])]
for r, head, toks in want:
    rec = open(os.path.join(tree, 'ndk', 'recipes', r + '.sh')).read()
    m = re.search(head, ref, re.M)
    if not m:
        print('%s: section not found' % r)
        continue
    j = ref.find('\n### ', m.start() + 1)
    sec = '\n'.join(l for l in ref[m.start():j if j > 0 else None].splitlines() if not l.startswith('|'))
    words = set(re.findall(r'[^\s`,;()]+', sec))
    for t in toks:
        if t not in rec:
            print('%s: recipe lacks %s' % (r, t))
        elif t not in words:
            print('%s: %s' % (r, t))
PY
) || d2="python step failed: $d2"
if [ -z "$d2" ]; then ok "REFERENCES.md build quotes of htop, wg-quick, libuv, lldb-server and vim carry the recipe options"
else bad "REFERENCES.md build quotes miss: $(echo "$d2" | tr '\n' ' ')"; fi

# perf patch 0001: the temporary files perf opens again by name after mkstemp() (vDSO copy, decompressed kernel
# module, kcore extract) get their template from perf_tmp_template(), which uses the module's root-only directory
# for root; that directory is ROOTTMP of ndk/scripts/stage.py (MODID from ndk/scripts/common.py), and every
# template macro holds the longer root form so the buffers it sizes fit either directory
perftmp=$(python3 -I - "$ALT_TREE" <<'PY'
import os, re, sys
tree = sys.argv[1]
def read(*p):
    return open(os.path.join(tree, *p)).read()
m = re.search(r"^MODID = '([^']+)'$", read('ndk', 'scripts', 'common.py'), re.M)
st = read('ndk', 'scripts', 'stage.py')
d = re.search(r"^ROOTDIR = '([^']*)' \+ MODID$", st, re.M)
t = re.search(r"^ROOTTMP = ROOTDIR \+ '([^']*)'$", st, re.M)
if not (m and d and t):
    sys.exit(print('MODID/ROOTDIR/ROOTTMP not found in common.py/stage.py'))
rootdir = d.group(1) + m.group(1)
roottmp = rootdir + t.group(1)
patch = read('ndk', 'patches', 'perf', '0001-temporary-files-in-data-local-tmp.patch')
new, removed = {}, {}
for sec in re.split(r'^\+\+\+ b/tools/perf/', patch, flags=re.M)[1:]:
    name, body = sec.split('\n', 1)
    lines = [l for l in body.split('\n') if not l.startswith(('@@', '--- '))]
    new[name] = '\n'.join(l[1:] for l in lines if l[:1] in ('+', ' '))
    removed[name] = '\n'.join(l[1:] for l in lines if l[:1] == '-')
added = '\n'.join(l[1:] for l in patch.split('\n') if l.startswith('+') and not l.startswith('+++'))
for lit in re.findall(r'"(/data/local/[^"]*)"', added):
    if not (lit.startswith('/data/local/tmp') or lit in (rootdir, roottmp) or lit.startswith(roottmp + '/')):
        print('literal %s is not under ROOTTMP %s' % (lit, roottmp))
if '"%s"' % roottmp not in added:
    print('no helper directory constant "%s"' % roottmp)
for f, macro, base in (('util/dso.h', 'KMOD_DECOMP_NAME', 'perf-kmod'), ('util/symbol.h', 'PERF_KCORE_EXTRACT', 'perf-kcore'),
                       ('util/vdso.c', 'VDSO__TEMP_FILE_NAME', 'perf-vdso.so')):
    want = '#define %s\\s+"%s/%s-XXXXXX"' % (macro, re.escape(roottmp), re.escape(base))
    if not re.search(want, new.get(f, '')):
        print('%s: %s is not the root template %s/%s-XXXXXX' % (f, macro, roottmp, base))
call = r'perf_tmp_template\(%s[^;]*"%s"\);\s*\n'
dso = new.get('util/dso.c', '')
if not re.search(r'^void perf_tmp_template\(char \*buf, size_t len, const char \*base\)$', dso, re.M) \
        or 'geteuid() == 0' not in dso or 'void perf_tmp_template(' not in new.get('util/dso.h', ''):
    print('util/dso.c/dso.h: perf_tmp_template() with the euid 0 choice not defined and declared')
if not re.search(call % (r'tmpbuf', 'perf-kmod') + r'\s*fd = mkstemp\(tmpbuf\);', dso):
    print('util/dso.c: filename__decompress() mkstemp(tmpbuf) not filled by perf_tmp_template()')
se = new.get('util/symbol-elf.c', '')
if not re.search(call % (r'kce->extract_filename', 'perf-kcore'), se) or 'strcpy(kce->extract_filename' in se \
        or 'strcpy(kce->extract_filename, PERF_KCORE_EXTRACT);' not in removed.get('util/symbol-elf.c', ''):
    print('util/symbol-elf.c: kcore_extract__create() not filled by perf_tmp_template()')
n = len(re.findall(call % ('', 'perf-vdso.so') + r'\s*fd = mkstemp\(', new.get('util/vdso.c', '')))
if n != 2:
    print('util/vdso.c: %d of the 2 mkstemp() sites filled by perf_tmp_template()' % n)
PY
) || perftmp="python step failed: $perftmp"
if [ -z "$perftmp" ]; then
  ok "perf 0001: vDSO (2 sites), kmod and kcore templates from perf_tmp_template(), root directory = stage.py ROOTTMP"
else bad "perf 0001 temporary files: $(echo "$perftmp" | tr '\n' ' ')"; fi

# README "Contents": the Recipe, Version, Linkage and Licence (SPDX) cells of every command's row are those of its
# recipe in ndk/tools.tsv (VERSION, LINKAGE with static as default, LICENSE); the release only rewrites the size cell
fields=$(for r in "$ALT_TREE"/ndk/recipes/*.sh; do
           ( VERSION='' LINKAGE='' LICENSE=''; . "$r"; printf '%s|%s|%s|%s\n' "$(basename "$r" .sh)" "$VERSION" "${LINKAGE:-static}" "$LICENSE" )
         done)
drift=$(printf '%s\n' "$fields" | python3 -I -c '
import re, sys
tree = sys.argv[1]
rec = {}
for l in sys.stdin.read().splitlines():
    n, v, k, lic = l.split("|")
    rec[n] = (n, v, k, lic)
tool = {}
for l in open(tree + "/ndk/tools.tsv"):
    if l.strip() and not l.lstrip().startswith("#") and l.split()[0] != "-":
        tool[l.split()[0]] = l.split()[1]
rows = {}
for m in re.finditer(r"^\| `([^`]+)` \| ([^|]+) \| ([^|]+) \| ([^|]+) \| [0-9]+(?: \(=[^)|]*\))? \| ([^|]*) \|$",
                     open(tree + "/README.md").read(), re.M):
    rows[m.group(1)] = tuple(x.strip() for x in m.groups()[1:])
for c in sorted(set(tool) | set(rows)):
    want = rec.get(tool.get(c))
    if rows.get(c) != want:
        print("%s: README %s, recipe %s" % (c, rows.get(c), want))
' "$ALT_TREE") || drift="python check failed"
if [ -z "$drift" ]; then
  ok "README Contents: the recipe, version, linkage and licence cells of every command's row match its recipe"
else
  bad "README Contents rows that differ from the recipe: $(printf '%s\n' "$drift" | head -n 5 | tr '\n' ';') ($(printf '%s\n' "$drift" | wc -l) rows)"
fi

# README "Build and runtime details": the "Dynamic:" list names exactly the commands whose recipe has LINKAGE=dynamic
lst=$(python3 -I -c '
import re, sys
m = re.search(r"Dynamic: (.*?)\. Everything else is static\.", open(sys.argv[1] + "/README.md").read(), re.S)
print("\n".join(sorted(set(re.split(r"[\s,/]+", m.group(1))) - {""})))' "$ALT_TREE") || lst="python check failed"
dyn=$(printf '%s\n' "$fields" | awk -F'|' '$3 == "dynamic" {print $1}' | LC_ALL=C sort)
want=$(awk '!/^#/ && NF && $1 != "-" {print $2, $1}' "$ALT_TREE/ndk/tools.tsv" | LC_ALL=C sort |
       LC_ALL=C join - <(printf '%s\n' "$dyn") | awk '{print $2}' | LC_ALL=C sort)
if [ "$lst" = "$want" ]; then
  ok "README Dynamic: list names exactly the $(printf '%s\n' "$want" | wc -l) commands of LINKAGE=dynamic recipes"
else
  bad "README Dynamic: list differs from the LINKAGE=dynamic commands: $(diff <(printf '%s\n' "$want") <(printf '%s\n' "$lst") | grep '^[<>]' | tr '\n' ' ')"
fi

# zip, unzip: Debian's patch series is applied in a loop over debian/patches/series; a missing or empty series
# must stop the build, not give Info-ZIP without the patches. build() runs with its commands stubbed (tar, patch,
# make, the configure script, install_bin) in a source dir that has the series and the files build() reads.
h=$(alt_scratch) || exit 2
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
