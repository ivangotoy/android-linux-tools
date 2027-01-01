# ndk/scripts/stage.py (real script, in bwrap) against a synthetic /work/out: every tools.tsv program is a copy of
# a host ELF, one meta record per recipe, a fake NDK sysroot. The module must ship the NDK sysroot NOTICE (bionic,
# linked into every program) with a licence row in NOTICE.txt and MANIFEST.json, and the licence of a library that
# a tool links only through another library (jq -> alt-test-a -> alt-test-b; build.sh links every transitive
# dependency). check.py and layout_test.py (real scripts) then run on the staged module (see below). The meta records
# carry the install_link pairs of the multi-call programs (dump.f2fs -> fsck.f2fs, ...), with the old copies still
# in /work/out/bin: the module ships each target once and lists the other names in etc/alt-links.
. "$ALT_TESTS/lib.sh"
ALT_TOOLS="$ALT_TOOLS readelf"
h=$(alt_scratch) || exit 2
mkdir -p "$h/work/out/meta" "$h/work/out/bin" "$h/work/out/data" "$h/work/stage" "$h/sysroot"
python3 -I - "$ALT_TREE/ndk/tools.tsv" "$h/work/out" "$(type -P true)" <<'PY'
import json, os, shutil, sys
tsv, out, elf = sys.argv[1:4]
recipes = {'ncurses', 'cacert'}
bins = {}
for line in open(tsv):
    if line.strip() and not line.startswith('#'):
        name, recipe, binary = line.split()[:3]
        recipes.add(recipe)
        bins.setdefault(recipe, []).append(binary)
        shutil.copyfile(elf, os.path.join(out, 'bin', binary))
deps = {'jq': ['alt-test-a'], 'alt-test-a': ['alt-test-b'], 'alt-test-b': []}
LINKS = {'dump.f2fs': 'fsck.f2fs', 'resize.f2fs': 'fsck.f2fs', 'sload.f2fs': 'fsck.f2fs', 'sqfstar': 'mksquashfs',
         'sqfscat': 'unsquashfs', 'mount.nfs4': 'mount.nfs', 'umount.nfs': 'mount.nfs', 'umount.nfs4': 'mount.nfs',
         'git-remote-https': 'git-remote-http'}
for r in recipes | set(deps):
    links = {n: t for n, t in LINKS.items() if n in bins.get(r, [])}
    json.dump({'recipe': r, 'version': '1.0', 'url': 'https://example.org/%s-1.0.tar.gz' % r, 'sha256': '0' * 64,
               'checksum_source': 'example', 'license': 'MIT', 'deps': deps.get(r, []), 'patches': [], 'bins': bins.get(r, []),
               'recipe_hash': '0' * 16, 'linkage': 'static', 'links': links}, open(os.path.join(out, 'meta', r + '.json'), 'w'))
for r in ('alt-test-a', 'alt-test-b'):
    os.makedirs(os.path.join(out, 'licenses', r))
    open(os.path.join(out, 'licenses', r, 'COPYING'), 'w').write('example licence of %s\n' % r)
open(os.path.join(out, 'data', 'cacert.pem'), 'w').write('# example CA bundle\n')
# terminfo as the ncurses recipe leaves it: its TERMS entries and the aliases tic writes with them
for t in ('x/xterm', 'k/kitty', 'i/iterm2', 'i/iTerm2.app'):
    os.makedirs(os.path.join(out, 'data', 'terminfo', t[0]), exist_ok=True)
    open(os.path.join(out, 'data', 'terminfo', t), 'w').write('example terminfo %s\n' % t)
PY
printf 'Copyright (c) example\nRedistribution and use in source and binary forms ...\n' > "$h/sysroot/NOTICE"
alt_bwrap "$h/root" "$ALT_TREE" "$h/work" --ro-bind "$h/sysroot" /opt/ndk/toolchains/llvm/prebuilt/linux-x86_64/sysroot \
  --setenv SYSROOT /opt/ndk/toolchains/llvm/prebuilt/linux-x86_64/sysroot --setenv NDK_RELEASE r30 --setenv API 35 \
  python3 -I /src/ndk/scripts/stage.py > "$h/stage.txt" 2>&1 || { bad "stage.py failed: $(tail -n 3 "$h/stage.txt")"; rm -rf "$h"; exit 1; }
st="$h/work/stage/module/android-linux-tools"
if cmp -s "$h/sysroot/NOTICE" "$st/share/licenses/ndk/android-ndk-sysroot/NOTICE"; then
  ok "NDK sysroot NOTICE shipped as share/licenses/ndk/android-ndk-sysroot/NOTICE"
else
  bad "NDK sysroot NOTICE not in share/licenses/ndk/android-ndk-sysroot/"
fi
if grep -q '^android-ndk-sysroot  *r30 ' "$st/share/licenses/NOTICE.txt"; then ok "NOTICE.txt row"; else bad "no NOTICE.txt row for android-ndk-sysroot"; fi
python3 -I - "$st/system/etc/android-linux-tools/share/android-linux-tools/MANIFEST.json" <<'PY' && ok "MANIFEST.json licence row" || bad "no MANIFEST.json licence row for android-ndk-sysroot"
import json, sys
rows = [r for r in json.load(open(sys.argv[1]))['licenses'] if r['name'] == 'android-ndk-sysroot']
assert len(rows) == 1 and rows[0]['license_files'] == ['share/licenses/ndk/android-ndk-sysroot/NOTICE'], rows
assert rows[0]['version'] == 'r30' and len(rows[0]['sha256']) == 64, rows
PY

# a library reached only through another library: licence file, NOTICE.txt row and MANIFEST.json row
python3 -I - "$st/system/etc/android-linux-tools/share/android-linux-tools/MANIFEST.json" "$st" <<'PY' && ok "licence of a transitive-only dependency shipped" || bad "no licence for a transitive-only dependency (alt-test-b)"
import json, os, sys
st = sys.argv[2]
rows = {r['name']: r for r in json.load(open(sys.argv[1]))['licenses']}
assert 'alt-test-a' in rows and 'alt-test-b' in rows, sorted(rows)
assert rows['alt-test-b']['license_files'] == ['share/licenses/ndk/alt-test-b/COPYING'], rows['alt-test-b']
assert os.path.isfile(os.path.join(st, 'share/licenses/ndk/alt-test-b/COPYING'))
assert any(l.startswith('alt-test-b ') for l in open(os.path.join(st, 'share/licenses/NOTICE.txt')))
PY

# multi-call programs: libexec holds each target once and none of its other names (the copies left in /work/out/bin
# are not shipped); etc/alt-links lists the nine names; their wrappers exec "$ALTDIR/libexec/<name>" (the hardlink
# customize.sh makes); MANIFEST.json names the linked program
lx="$st/system/etc/android-linux-tools/libexec"
lbad=
for t in fsck.f2fs mksquashfs unsquashfs mount.nfs git-remote-http; do [ -f "$lx/$t" ] || lbad="$lbad missing:$t"; done
for n in dump.f2fs resize.f2fs sload.f2fs sqfstar sqfscat mount.nfs4 umount.nfs umount.nfs4 git-remote-https; do
  [ -e "$lx/$n" ] && lbad="$lbad shipped:$n"
done
want_links='dump.f2fs fsck.f2fs
git-remote-https git-remote-http
mount.nfs4 mount.nfs
resize.f2fs fsck.f2fs
sload.f2fs fsck.f2fs
sqfscat unsquashfs
sqfstar mksquashfs
umount.nfs mount.nfs
umount.nfs4 mount.nfs'
[ "$(cat "$st/system/etc/android-linux-tools/etc/alt-links" 2>/dev/null)" = "$want_links" ] || lbad="$lbad alt-links:$(tr '\n' ',' < "$st/system/etc/android-linux-tools/etc/alt-links" 2>/dev/null)"
for w in dump.f2fs-ng resize.f2fs sqfscat umount.nfs4; do
  grep -q "^exec \"\$ALTDIR/libexec/${w%-ng}\" \"\$@\"\$" "$st/system/bin/$w" || lbad="$lbad wrapper:$w"
done
python3 -I - "$st/system/etc/android-linux-tools/share/android-linux-tools/MANIFEST.json" <<'PY' || lbad="$lbad manifest"
import json, sys
t = {r['libexec']: r for r in json.load(open(sys.argv[1]))['tools']}
assert t['sqfstar'].get('link') == 'mksquashfs' and t['dump.f2fs'].get('link') == 'fsck.f2fs', t['sqfstar']
assert 'link' not in t['mksquashfs'] and 'link' not in t['jq'], t['mksquashfs']
PY
if [ -z "$lbad" ]; then ok "multi-call programs: each target shipped once, nine names in etc/alt-links, wrappers exec the linked name"; else bad "multi-call programs:$lbad"; fi

# terminfo: every entry of data/terminfo ships (not a list of names kept in stage.py)
tmiss=
for t in x/xterm k/kitty i/iterm2 i/iTerm2.app; do
  cmp -s "$h/work/out/data/terminfo/$t" "$st/system/etc/android-linux-tools/share/terminfo/$t" || tmiss="$tmiss $t"
done
if [ -z "$tmiss" ]; then ok "terminfo: every compiled entry shipped (kitty, iTerm2.app alias)"; else bad "terminfo not shipped:$tmiss"; fi

# uninstall.sh is staged in the module root next to customize.sh, mode 0644 like it
if cmp -s "$ALT_TREE/ndk/module/uninstall.sh" "$st/uninstall.sh" && [ "$(stat -c %a "$st/uninstall.sh")" = 644 ]; then
  ok "uninstall.sh staged in the module root (0644)"
else
  bad "uninstall.sh not staged in the module root with mode 0644"
fi

# customize.sh is staged with the build's API level (API 35 above) written in for its install-time API check
if grep -qx 'alt_min_api=35' "$st/customize.sh" && ! grep -q '@API@' "$st/customize.sh"; then
  ok "customize.sh staged with alt_min_api=35 from API"
else
  bad "customize.sh staged without alt_min_api=35: $(grep -n 'alt_min_api=' "$st/customize.sh")"
fi

# every staged wrapper: sh -n and bash --posix -n, ALTDIR on line 2 (within the first 400 bytes, the marker
# customize.sh and phone-test.sh look for), no $MODDIR and no /data/adb
wbad=
for w in "$st"/system/bin/*; do
  sh -n "$w" 2>/dev/null && bash --posix -n "$w" 2>/dev/null || wbad="$wbad syntax:${w##*/}"
  [ "$(sed -n 2p "$w")" = ALTDIR=/system/etc/android-linux-tools ] || wbad="$wbad line2:${w##*/}"
  head -c 400 "$w" | grep -q '^ALTDIR=/system/etc/android-linux-tools$' || wbad="$wbad marker:${w##*/}"
  grep -q -e MODDIR -e /data/adb "$w" && wbad="$wbad datadb:${w##*/}"
done
if [ -z "$wbad" ]; then ok "wrappers: syntax, ALTDIR line 2, no \$MODDIR or /data/adb ($(ls "$st/system/bin" | wc -l) files)"; else bad "wrappers:$wbad"; fi

# the adb wrapper stage.py wrote, under busybox ash (digtvbg.com:6000/home/alpine:latest) in front of a stub adb that prints its HOME:
# with a HOME it cannot write, root gets the root-only /data/local/android-linux-tools (never /data/local/tmp,
# which the shell user controls), other uids get /data/local/tmp, and root stops with a message (exit 1) when
# /data/local is read-only
if command -v docker >/dev/null && docker image inspect "$ALT_IMAGE" >/dev/null 2>&1; then
  mkdir -p "$h/adb/local"
  cp "$st/system/bin/adb" "$h/adb/adb"
  if grep -q -e MODDIR -e /data/adb "$h/adb/adb"; then bad "adb wrapper references \$MODDIR or /data/adb"; fi
  cat > "$h/adb/run.sh" <<'SH'
mkdir -p /system/bin /system/etc/android-linux-tools/libexec /data/local/tmp && ln -s /bin/sh /system/bin/sh
printf '#!/bin/sh\necho "HOME=$HOME"\n' > /system/etc/android-linux-tools/libexec/adb
chmod 755 /system/etc/android-linux-tools/libexec/adb
cp /w/adb /system/bin/adb && chmod 755 /system/bin/adb && chmod 1777 /data/local/tmp
HOME=/nonexistent /system/bin/adb 2>&1
HOME=/nonexistent su -s /bin/sh nobody -c /system/bin/adb 2>&1
echo "mode $(stat -c %a /data/local/android-linux-tools 2>/dev/null)"
SH
  out=$(alt_drun adb --network none -v "$h/adb:/w:ro" "$ALT_IMAGE" sh /w/run.sh 2>&1)
  case "$out" in
    "HOME=/data/local/android-linux-tools"$'\n'"HOME=/data/local/tmp"$'\n'"mode 700") ok "adb wrapper: root HOME /data/local/android-linux-tools (0700), other uids /data/local/tmp" ;;
    *) bad "adb wrapper HOME: $(echo "$out" | tr '\n' ' ')" ;;
  esac
  out=$(alt_drun adb-ro --network none -v "$h/adb:/w:ro" -v "$h/adb/local:/data/local:ro" "$ALT_IMAGE" \
    sh -c 'mkdir -p /system/bin /system/etc/android-linux-tools/libexec && ln -s /bin/sh /system/bin/sh
printf "#!/bin/sh\necho HOME=\$HOME\n" > /system/etc/android-linux-tools/libexec/adb
chmod 755 /system/etc/android-linux-tools/libexec/adb
HOME=/nonexistent sh /w/adb 2>&1; echo "rc=$?"' 2>&1)
  case "$out" in
    "adb: cannot use /data/local/android-linux-tools for the key pair"*$'\n'"rc=1") ok "adb wrapper: root stops with a message (no /data/local/tmp fallback) when /data/local is read-only" ;;
    *) bad "adb wrapper, root with /data/local read-only: $(echo "$out" | tr '\n' ' ')" ;;
  esac

  # TMPDIR of the wrappers (busybox ash as uid 0 and as nobody; stub programs print what they get). Only the opt-in
  # tools (stage.py ROOT_TMPDIR_TOOLS, here mkfs.erofs) give root with TMPDIR unset the root-only
  # /data/local/android-linux-tools/tmp; other wrappers keep /data/local/tmp; a TMPDIR the caller set is kept,
  # except that root-only path for a caller that cannot write it. Under umask 000, whichever creator runs first
  # (adb wrapper or mkfs.erofs wrapper), both directory levels end up 0700. A planted symlink for the tmp level
  # makes root fall back to /data/local/tmp without a message.
  mkdir -p "$h/tw"
  for w in mkfs.erofs jq tmux adb fzf bash zsh; do cp "$st/system/bin/$w" "$h/tw/$w"; done
  cat > "$h/tw/run.sh" <<'SH'
umask 000
mkdir -p /system/bin /system/etc/android-linux-tools/libexec /data/local/tmp && ln -s /bin/sh /system/bin/sh
chmod 751 /data/local && chmod 1777 /data/local/tmp
for t in mkfs.erofs jq adb; do printf '#!/bin/sh\necho "TMPDIR=$TMPDIR HOME=$HOME"\n' > /system/etc/android-linux-tools/libexec/$t; done
printf '#!/bin/sh\necho "TMUX_TMPDIR=$TMUX_TMPDIR"\n' > /system/etc/android-linux-tools/libexec/tmux
printf '#!/bin/sh\necho "TMPDIR=$TMPDIR FZF=${ALT_FZF_TMPDIR-unset}"\n' > /system/etc/android-linux-tools/libexec/fzf
for t in bash zsh; do printf '#!/bin/sh\necho "%s TMPDIR=$TMPDIR B=${ALT_BASH_TMPDIR-unset} Z=${ALT_ZSH_TMPDIR-unset}"\n' $t > /system/etc/android-linux-tools/libexec/$t; done
chmod 755 /system/etc/android-linux-tools/libexec/*
for w in mkfs.erofs jq tmux adb fzf bash zsh; do cp /w/$w /system/bin/$w && chmod 755 /system/bin/$w; done
R=/data/local/android-linux-tools/tmp
m() { echo "modes $(stat -c %a /data/local/android-linux-tools 2>/dev/null || echo none) $(stat -c %a $R 2>/dev/null || echo none)"; }
case "$1" in
  adb-first) env -u TMPDIR HOME=/nonexistent /system/bin/adb; m; env -u TMPDIR /system/bin/mkfs.erofs; m ;;
  listed-first) env -u TMPDIR /system/bin/mkfs.erofs; m; env -u TMPDIR HOME=/nonexistent /system/bin/adb; m ;;
  cases)
    env -u TMPDIR /system/bin/jq
    TMPDIR=/data/local/tmp/other /system/bin/mkfs.erofs
    env -u TMPDIR /system/bin/mkfs.erofs
    su -s /bin/sh nobody -c "TMPDIR=$R /system/bin/mkfs.erofs; TMPDIR=$R /system/bin/jq; unset TMPDIR; /system/bin/mkfs.erofs; TMUX_TMPDIR=$R TMPDIR=$R /system/bin/tmux" ;;
  planted) mkdir -m 700 /data/local/android-linux-tools && ln -s /data/local/tmp $R
    env -u TMPDIR /system/bin/mkfs.erofs 2>&1 ;;
  tmux)
    TMPDIR=/data/local/tmp /system/bin/tmux
    TMUX_TMPDIR=/data/local/tmp/mine /system/bin/tmux
    su -s /bin/sh nobody -c "TMPDIR=/data/local/tmp/app /system/bin/tmux; unset TMPDIR; /system/bin/tmux"
    m ;;
  tmux-planted) mkdir -m 700 /data/local/android-linux-tools && ln -s /data/local/tmp $R
    TMPDIR=/data/local/tmp /system/bin/tmux 2>&1; echo "rc=$?" ;;
  fzf)
    TMPDIR=/data/local/tmp /system/bin/fzf
    env -u TMPDIR /system/bin/fzf
    TMPDIR=/root ALT_FZF_TMPDIR=/data/local/tmp /system/bin/fzf
    su -s /bin/sh nobody -c "unset TMPDIR; ALT_FZF_TMPDIR=$R /system/bin/fzf"
    m ;;
  fzf-planted) mkdir -m 700 /data/local/android-linux-tools && ln -s /data/local/tmp $R
    TMPDIR=/data/local/tmp /system/bin/fzf 2>&1; echo "rc=$?" ;;
  shells)
    for s in bash zsh; do
      TMPDIR=/data/local/tmp /system/bin/$s
      TMPDIR=/root ALT_BASH_TMPDIR=/data/local/tmp ALT_ZSH_TMPDIR=/data/local/tmp /system/bin/$s
      su -s /bin/sh nobody -c "unset TMPDIR; ALT_BASH_TMPDIR=$R ALT_ZSH_TMPDIR=$R /system/bin/$s"
    done
    m ;;
  shells-planted) mkdir -m 700 /data/local/android-linux-tools && ln -s /data/local/tmp $R
    /system/bin/bash 2>&1; /system/bin/zsh 2>&1; echo "rc=$?" ;;
esac
SH
  # nstat/ifstat history: root gets the root-only tmp whatever TMPDIR says, never /data/local/tmp; with that
  # directory unusable (planted symlink) the variable stays unset; other uids get the upstream name under TMPDIR;
  # a value the caller set is kept; ifstat -x/--extended leaves IFSTAT_HISTORY unset
  for w in nstat ifstat; do cp "$st/system/bin/$w" "$h/tw/$w"; done
  cat > "$h/tw/hist.sh" <<'SH'
mkdir -p /system/bin /system/etc/android-linux-tools/libexec /data/local/tmp && ln -s /bin/sh /system/bin/sh
chmod 751 /data/local && chmod 1777 /data/local/tmp
for t in nstat ifstat; do printf '#!/bin/sh\necho "%s NSTAT=$NSTAT_HISTORY IFSTAT=$IFSTAT_HISTORY"\n' $t > /system/etc/android-linux-tools/libexec/$t; done
chmod 755 /system/etc/android-linux-tools/libexec/*
for w in nstat ifstat; do cp /w/$w /system/bin/$w && chmod 755 /system/bin/$w; done
[ "$1" = planted ] && mkdir -m 700 /data/local/android-linux-tools && ln -s /data/local/tmp /data/local/android-linux-tools/tmp
env -u TMPDIR /system/bin/nstat
TMPDIR=/data/local/tmp /system/bin/nstat
TMPDIR=/data/local/tmp /system/bin/ifstat
[ "$1" = planted ] && exit 0
NSTAT_HISTORY=/data/local/tmp/mine /system/bin/nstat
/system/bin/ifstat -x cpu_hits
/system/bin/ifstat --extended=cpu_hits
/system/bin/ifstat -a wlan0
su -s /bin/sh nobody -c "unset TMPDIR; /system/bin/nstat; /system/bin/ifstat"
SH
  for c in normal planted; do
    out=$(alt_drun "hist-$c" --network none -v "$h/tw:/w:ro" "$ALT_IMAGE" sh /w/hist.sh "$c" 2>&1)
    R=/data/local/android-linux-tools/tmp
    case "$c" in
      normal) want="nstat NSTAT=$R/.nstat.u0 IFSTAT=
nstat NSTAT=$R/.nstat.u0 IFSTAT=
ifstat NSTAT= IFSTAT=$R/.ifstat.u0
nstat NSTAT=/data/local/tmp/mine IFSTAT=
ifstat NSTAT= IFSTAT=
ifstat NSTAT= IFSTAT=
ifstat NSTAT= IFSTAT=$R/.ifstat.u0
nstat NSTAT=/data/local/tmp/.nstat.u65534 IFSTAT=
ifstat NSTAT= IFSTAT=/data/local/tmp/.ifstat.u65534" ;;
      planted) want="nstat NSTAT= IFSTAT=
nstat NSTAT= IFSTAT=
ifstat NSTAT= IFSTAT=" ;;
    esac
    if [ "$out" = "$want" ]; then ok "nstat/ifstat history: $c"; else bad "nstat/ifstat history $c: $(echo "$out" | tr '\n' '|')"; fi
  done
  # tmux: root without TMUX_TMPDIR gets the root-only tmp (0700) whatever TMPDIR says, and stops with a message
  # when that directory is a planted symlink (never /data/local/tmp, where the shell user could swap root's tmux-0
  # after tmux checked it); a TMUX_TMPDIR the caller set is kept; other uids get their TMPDIR, else /data/local/tmp
  # fzf: root in /data/local/tmp gets the root-only tmp in ALT_FZF_TMPDIR (--popup runs a script from there), and
  # stops when it is a planted symlink; TMPDIR stays; other uids never get the variable. bash and zsh: the same with
  # their own variables (fc runs a file from there), but they start without it when it is a planted symlink
  for c in adb-first listed-first cases planted tmux tmux-planted fzf fzf-planted shells shells-planted; do
    out=$(alt_drun "tmpdir-$c" --network none -v "$h/tw:/w:ro" "$ALT_IMAGE" sh /w/run.sh "$c" 2>&1)
    case "$c" in
      adb-first) want="TMPDIR=/data/local/tmp HOME=/data/local/android-linux-tools
modes 700 none
TMPDIR=/data/local/android-linux-tools/tmp HOME=/root
modes 700 700" ;;
      listed-first) want="TMPDIR=/data/local/android-linux-tools/tmp HOME=/root
modes 700 700
TMPDIR=/data/local/tmp HOME=/data/local/android-linux-tools
modes 700 700" ;;
      cases) want="TMPDIR=/data/local/tmp HOME=/root
TMPDIR=/data/local/tmp/other HOME=/root
TMPDIR=/data/local/android-linux-tools/tmp HOME=/root
TMPDIR=/data/local/tmp HOME=/
TMPDIR=/data/local/tmp HOME=/
TMPDIR=/data/local/tmp HOME=/
TMUX_TMPDIR=/data/local/tmp" ;;
      planted) want="TMPDIR=/data/local/tmp HOME=/root" ;;
      tmux) want="TMUX_TMPDIR=/data/local/android-linux-tools/tmp
TMUX_TMPDIR=/data/local/tmp/mine
TMUX_TMPDIR=/data/local/tmp/app
TMUX_TMPDIR=/data/local/tmp
modes 700 700" ;;
      tmux-planted) want="tmux: cannot use /data/local/android-linux-tools/tmp for the socket directory (it must be a directory of root, not a symlink); set TMUX_TMPDIR to a directory only root can write
rc=1" ;;
      fzf) want="TMPDIR=/data/local/tmp FZF=/data/local/android-linux-tools/tmp
TMPDIR=/data/local/tmp FZF=/data/local/android-linux-tools/tmp
TMPDIR=/root FZF=unset
TMPDIR=/data/local/tmp FZF=unset
modes 700 700" ;;
      fzf-planted) want="fzf: cannot use /data/local/android-linux-tools/tmp for temporary files (it must be a directory of root, not a symlink); set TMPDIR to a directory only root can write
rc=1" ;;
      shells) want="bash TMPDIR=/data/local/tmp B=/data/local/android-linux-tools/tmp Z=unset
bash TMPDIR=/root B=unset Z=/data/local/tmp
bash TMPDIR=/data/local/tmp B=unset Z=/data/local/android-linux-tools/tmp
zsh TMPDIR=/data/local/tmp B=unset Z=/data/local/android-linux-tools/tmp
zsh TMPDIR=/root B=/data/local/tmp Z=unset
zsh TMPDIR=/data/local/tmp B=/data/local/android-linux-tools/tmp Z=unset
modes 700 700" ;;
      shells-planted) want="bash TMPDIR=/data/local/tmp B=unset Z=unset
zsh TMPDIR=/data/local/tmp B=unset Z=unset
rc=0" ;;
    esac
    if [ "$out" = "$want" ]; then ok "wrapper TMPDIR: $c"; else bad "wrapper TMPDIR $c: $(echo "$out" | tr '\n' '|') want $(echo "$want" | tr '\n' '|')"; fi
  done

  # the wrapper code of single tools (busybox ash as uid 0 and as nobody; stub programs print their arguments, each in
  # [], and ALT_DNS_SERVERS/XDG_CACHE_HOME; a stub dns-servers prints the servers of /dns, nothing without it):
  #   curl: no --cacert/--capath that would stay trusted beside the caller's, --proxy-capath with the store for an
  #         https:// proxy unless the caller names a directory (-q/--disable stays first); SSL_CERT_DIR the system
  #         store, else the conscrypt APEX store, else unset; not set when the caller's CURL_CA_BUNDLE, SSL_CERT_FILE or SSL_CERT_DIR names certificates
  #   drill (dns): @<first server> appended when no @server is given; nothing appended without a server
  #   dig, nmap (dnsenv): ALT_DNS_SERVERS = the servers, space-separated; a value the caller set is kept
  #   dropbear: root without -r gets -R first and /data/local/dropbear (0700); with -r, and for other uids, the
  #             arguments are passed as given
  #   tldr: with HOME not writable and neither XDG_CACHE_HOME nor TEALDEER_CACHE_DIR set, root gets
  #         /data/local/android-linux-tools/cache (0700), other uids $TMPDIR/.cache (the caller's TMPDIR, else
  #         /data/local/tmp); otherwise nothing is set
  mkdir -p "$h/sw"
  for w in curl drill dig nmap dropbear tldr; do cp "$st/system/bin/$w" "$h/sw/$w"; done
  cat > "$h/sw/run.sh" <<'SH'
A=/system/etc/android-linux-tools
mkdir -p /system/bin $A/libexec $A/share/android-linux-tools /data/local/tmp && ln -s /bin/sh /system/bin/sh
chmod 751 /data/local && chmod 1777 /data/local/tmp
cat > $A/libexec/curl <<'EOF'
#!/bin/sh
printf '%s' "${0##*/}"
for a in "$@"; do printf ' [%s]' "$a"; done
echo " D=[${ALT_DNS_SERVERS-unset}] X=[${XDG_CACHE_HOME-unset}]"
EOF
for t in drill dig nmap dropbear tldr; do cp $A/libexec/curl $A/libexec/$t; done
printf '#!/bin/sh\n[ -f /dns ] && cat /dns\nexit 0\n' > $A/share/android-linux-tools/dns-servers
printf '#!/bin/sh\nprintf curl\nfor a in "$@"; do printf " [%%s]" "$a"; done\necho " C=[${SSL_CERT_DIR-unset}]"\n' > $A/libexec/curl
chmod 755 $A/libexec/* $A/share/android-linux-tools/dns-servers
for w in curl drill dig nmap dropbear tldr; do cp /w/$w /system/bin/$w && chmod 755 /system/bin/$w; done
unset XDG_CACHE_HOME TEALDEER_CACHE_DIR ALT_DNS_SERVERS
mkdir -p /system/etc/security/cacerts /apex/com.android.conscrypt/cacerts
/system/bin/curl -q -sI https://example.com
/system/bin/curl --disable https://example.com
/system/bin/curl -qsI https://example.com
/system/bin/curl https://example.com -q
/system/bin/curl --cacert /my/ca.pem https://example.com
/system/bin/curl --capath /my/ca https://example.com
CURL_CA_BUNDLE=/my/ca.pem /system/bin/curl https://example.com
SSL_CERT_FILE=/my/ca.pem /system/bin/curl https://example.com
SSL_CERT_DIR=/my/ca /system/bin/curl https://example.com
rmdir /system/etc/security/cacerts
/system/bin/curl https://example.com
rmdir /apex/com.android.conscrypt/cacerts
/system/bin/curl https://example.com
printf '192.0.2.53\n198.51.100.53\n' > /dns
/system/bin/drill example.com
/system/bin/drill example.com @198.51.100.1 AAAA
/system/bin/dig +short example.com
ALT_DNS_SERVERS=203.0.113.9 /system/bin/nmap -sn 192.0.2.1
rm /dns
/system/bin/drill example.com
/system/bin/dig example.com
/system/bin/dropbear -F -p 2222
echo "mode $(stat -c %a /data/local/dropbear)"
/system/bin/dropbear -F -r /data/local/tmp/key
su -s /bin/sh nobody -c '/system/bin/dropbear -F'
HOME=/nonexistent /system/bin/tldr tar
echo "mode $(stat -c %a /data/local/android-linux-tools/cache)"
HOME=/nonexistent XDG_CACHE_HOME=/data/local/tmp/mine /system/bin/tldr tar
HOME=/nonexistent TEALDEER_CACHE_DIR=/data/local/tmp/td /system/bin/tldr tar
HOME=/root /system/bin/tldr tar
su -s /bin/sh nobody -c 'unset TMPDIR; HOME=/nonexistent /system/bin/tldr tar'
su -s /bin/sh nobody -c 'TMPDIR=/data/local/tmp/nb HOME=/nonexistent /system/bin/tldr tar'
SH
  out=$(alt_drun single --network none -v "$h/sw:/w:ro" "$ALT_IMAGE" sh /w/run.sh 2>&1)
  C='C=[/system/etc/security/cacerts]'
  U='D=[unset] X=[unset]'
  X='[--proxy-capath] [/system/etc/security/cacerts]'
  want="curl [-q] $X [-sI] [https://example.com] $C
curl [--disable] $X [https://example.com] $C
curl [-qsI] [https://example.com] $C
curl $X [https://example.com] [-q] $C
curl $X [--cacert] [/my/ca.pem] [https://example.com] $C
curl [--capath] [/my/ca] [https://example.com] $C
curl $X [https://example.com] C=[unset]
curl $X [https://example.com] C=[unset]
curl [https://example.com] C=[/my/ca]
curl [--proxy-capath] [/apex/com.android.conscrypt/cacerts] [https://example.com] C=[/apex/com.android.conscrypt/cacerts]
curl [https://example.com] C=[unset]
drill [example.com] [@192.0.2.53] $U
drill [example.com] [@198.51.100.1] [AAAA] $U
dig [+short] [example.com] D=[192.0.2.53 198.51.100.53 ] X=[unset]
nmap [-sn] [192.0.2.1] D=[203.0.113.9] X=[unset]
drill [example.com] $U
dig [example.com] D=[] X=[unset]
dropbear [-R] [-F] [-p] [2222] $U
mode 700
dropbear [-F] [-r] [/data/local/tmp/key] $U
dropbear [-F] $U
tldr [tar] D=[unset] X=[/data/local/android-linux-tools/cache]
mode 700
tldr [tar] D=[unset] X=[/data/local/tmp/mine]
tldr [tar] $U
tldr [tar] $U
tldr [tar] D=[unset] X=[/data/local/tmp/.cache]
tldr [tar] D=[unset] X=[/data/local/tmp/nb/.cache]"
  # one ok/FAIL per line, so a failure names the wrapper case
  n=0
  while IFS= read -r w; do
    n=$((n + 1))
    g=$(printf '%s\n' "$out" | sed -n "${n}p")
    if [ "$g" = "$w" ]; then ok "wrapper ${w%% *} case $n: $w"; else bad "wrapper ${w%% *} case $n: got '$g', want '$w'"; fi
  done <<<"$want"
  [ "$(printf '%s\n' "$out" | wc -l)" = "$n" ] || bad "wrapper cases: $(printf '%s\n' "$out" | wc -l) output lines, want $n: $(printf '%s\n' "$out" | tail -n 3 | tr '\n' '|')"
else
  bad "adb wrapper: docker or the $ALT_IMAGE image missing"
fi

# check.py and layout_test.py (real scripts, in bwrap) on the staged module. Its programs are host ELFs, so check.py
# reports them (not aarch64, no Android note, version patterns, ...); none of its checks of the wrappers, scripts,
# customize.sh (as stage.py staged it) and module.prop may fail, and each defect added below (a wrapper under a FORBID
# name, a wrapper without its ALTDIR line) must add exactly its own errors. layout_test.py installs a ZIP of the
# staged module with its customize.sh and must pass; without the ALTDIR line of a wrapper it must fail naming it.
ALT_TOOLS="$ALT_TOOLS file"
# check_errs: the sorted ERR lines of check.py on the staged module
check_errs() {
  alt_bwrap "$h/root" "$ALT_TREE" "$h/work" --setenv API 35 python3 -I /src/ndk/scripts/check.py 2>&1 | sed -n 's/^ERR //p' | sort
}
# layout ZIP: layout_test.py on a ZIP of the staged module; prints its output and rc
layout() {
  rm -rf "$h/work/layout" "$h/work/$1.zip"
  (cd "$st" && zip -q -r -y "$h/work/$1.zip" .)
  alt_bwrap "$h/root" "$ALT_TREE" "$h/work" python3 -I /src/ndk/scripts/layout_test.py "/work/$1.zip" /work/layout 2>&1
  echo "rc=$?"
}
base_errs=$(check_errs)
own=$(printf '%s\n' "$base_errs" | grep -E '^(wrapper|syntax|customize\.sh|module\.prop|module boot|runtime path|lib/|ELF files outside|dns-servers|phone-test|versionCode|link|linked|etc/alt-links)')
if [ -n "$base_errs" ] && [ -z "$own" ]; then
  ok "check.py: no wrapper, script, customize.sh or module.prop error on the staged module ($(printf '%s\n' "$base_errs" | wc -l) host-ELF errors)"
else
  bad "check.py on the staged module: $(printf '%s\n' "${own:-no errors at all (host ELFs must be reported)}" | head -n 5 | tr '\n' '|')"
fi
# the version audit of a linked name (sqfscat, which libexec holds only after customize.sh) reads its link target
if python3 -I - "$h/work/stage/host_checks.json" <<'PY'
import json, sys
v = json.load(open(sys.argv[1]))['version_audit']['sqfscat']
assert v['status'] != 'no program' and v.get('binary') == 'sqfscat', v
PY
then
  ok "check.py: the version audit of a linked name (sqfscat) reads its link target"
else
  bad "check.py version audit of sqfscat: $(printf '%s\n' "$base_errs" | grep 'sqfscat' | tr '\n' '|')"
fi
cp "$st/system/bin/jq" "$st/system/bin/lsof"
added=$(comm -13 <(printf '%s\n' "$base_errs") <(check_errs))
rm "$st/system/bin/lsof"
if [ "$added" = "wrapper bad: lsof" ]; then ok "check.py: a wrapper named lsof (FORBID) is an error"; else bad "check.py FORBID wrapper lsof: $(echo "$added" | tr '\n' '|')"; fi
out=$(layout ok)
case "$out" in
  *'"errors": 0'*rc=0) ok "layout_test.py: the staged module (with its customize.sh) installs cleanly" ;;
  *) bad "layout_test.py on the staged module: $(echo "$out" | tail -n 5 | tr '\n' '|')" ;;
esac
cp "$st/system/bin/jq" "$h/jq.orig"
sed -i '/^ALTDIR=/d' "$st/system/bin/jq"
added=$(comm -13 <(printf '%s\n' "$base_errs") <(check_errs))
out=$(layout noaltdir)
cp "$h/jq.orig" "$st/system/bin/jq"
if [ "$added" = "wrapper ALTDIR wrong: jq
wrapper jq: ALTDIR marker not within the first 400 bytes" ]; then
  ok "check.py: a wrapper without its ALTDIR line is an error"
else
  bad "check.py wrapper without ALTDIR: $(echo "$added" | tr '\n' '|')"
fi
case "$out" in
  *"ERR wrapper jq: ALTDIR is not /system/etc/android-linux-tools"*rc=1) ok "layout_test.py: a wrapper without its ALTDIR line fails the install simulation" ;;
  *) bad "layout_test.py wrapper without ALTDIR: $(echo "$out" | tail -n 5 | tr '\n' '|')" ;;
esac

# a linked name shipped as a file, and a link target missing from the ZIP: check.py names each; layout_test.py
# refuses the ZIP with the extra file and the install that leaves a dead name
cp "$lx/fsck.f2fs" "$lx/dump.f2fs"
added=$(comm -13 <(printf '%s\n' "$base_errs") <(check_errs) | grep -v '^not aarch64\|^no Android ELF note\|^ndk static wrong\|^ndk dynamic')
out=$(layout dup)
rm "$lx/dump.f2fs"
if [ "$added" = "linked name shipped as a file: libexec/dump.f2fs (customize.sh links it to fsck.f2fs)
unknown origin for libexec/dump.f2fs" ]; then
  ok "check.py: a linked name shipped as a file is an error"
else
  bad "check.py linked name shipped: $(echo "$added" | tr '\n' '|')"
fi
case "$out" in
  *"ERR libexec/dump.f2fs is in the ZIP, but customize.sh makes it a link of fsck.f2fs"*rc=1) ok "layout_test.py: a linked name in the ZIP fails" ;;
  *) bad "layout_test.py linked name in the ZIP: $(echo "$out" | tail -n 5 | tr '\n' '|')" ;;
esac
mv "$lx/unsquashfs" "$h/unsquashfs.orig"
added=$(comm -13 <(printf '%s\n' "$base_errs") <(check_errs))
out=$(layout notarget)
mv "$h/unsquashfs.orig" "$lx/unsquashfs"
case "$added" in
  *"link target missing: libexec/unsquashfs for sqfscat"*) ok "check.py: a link target missing from the module is an error" ;;
  *) bad "check.py missing link target: $(echo "$added" | tr '\n' '|')" ;;
esac
case "$out" in
  *"cannot link libexec/sqfscat to libexec/unsquashfs"*rc=1) ok "layout_test.py: the install stops when a link target is missing" ;;
  *) bad "layout_test.py missing link target: $(echo "$out" | tail -n 5 | tr '\n' '|')" ;;
esac
# a customize.sh that copies the target instead of linking it: layout_test.py names each name that is not a hardlink
cp "$st/customize.sh" "$h/customize.orig"
# shellcheck disable=SC2016
sed -i 's/alt_err=$(ln -f /alt_err=$(cp /' "$st/customize.sh"
out=$(layout copies)
cp "$h/customize.orig" "$st/customize.sh"
case "$out" in
  *"ERR after customize.sh libexec/dump.f2fs is not a hardlink of libexec/fsck.f2fs"*rc=1) ok "layout_test.py: a linked name that is a copy, not a hardlink, fails" ;;
  *) bad "layout_test.py copy instead of hardlink: $(echo "$out" | tail -n 5 | tr '\n' '|')" ;;
esac

# a program the recipe's last build did not install (not in its meta bins) but still in /work/out/bin from an earlier
# build: stage.py stops and names it instead of shipping the old binary
cp -a "$h/work/out/meta" "$h/meta.orig"
python3 -I - "$h/work/out/meta/jq.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
m['bins'] = []
json.dump(m, open(sys.argv[1], 'w'))
PY
if alt_bwrap "$h/root" "$ALT_TREE" "$h/work" --ro-bind "$h/sysroot" /opt/ndk/toolchains/llvm/prebuilt/linux-x86_64/sysroot \
     --setenv SYSROOT /opt/ndk/toolchains/llvm/prebuilt/linux-x86_64/sysroot --setenv NDK_RELEASE r30 --setenv API 35 \
     python3 -I /src/ndk/scripts/stage.py > "$h/stage-stale.txt" 2>&1; then
  bad "stage.py shipped jq although the last jq build did not install it"
elif grep -q 'not installed by the last build of its recipe .*: jq (jq)' "$h/stage-stale.txt"; then
  ok "stage.py stops on a program its recipe's last build did not install (jq)"
else
  bad "stage.py failed without naming the stale jq: $(tail -n 2 "$h/stage-stale.txt")"
fi

# install_link pairs stage.py refuses, each naming the link (the meta records as above, one recipe changed per case):
#   bad-link: a link target the recipe's last build did not install (unsquashfs not in the squashfs-tools bins)
#   dead: a target the recipe installed but no tools.tsv row ships (sqfscat -> alt-test-t), a dead name after the install
for c in bad-link dead; do
  rm -rf "$h/work/out/meta" && cp -a "$h/meta.orig" "$h/work/out/meta"
  python3 -I - "$h/work/out/meta/squashfs-tools.json" "$c" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
if sys.argv[2] == 'bad-link':
    m['bins'].remove('unsquashfs')
else:
    m['bins'].append('alt-test-t')
    m['links']['sqfscat'] = 'alt-test-t'
json.dump(m, open(sys.argv[1], 'w'))
PY
  cp "$h/work/out/bin/sqfscat" "$h/work/out/bin/alt-test-t"
  if alt_bwrap "$h/root" "$ALT_TREE" "$h/work" --ro-bind "$h/sysroot" /opt/ndk/toolchains/llvm/prebuilt/linux-x86_64/sysroot \
       --setenv SYSROOT /opt/ndk/toolchains/llvm/prebuilt/linux-x86_64/sysroot --setenv NDK_RELEASE r30 --setenv API 35 \
       python3 -I /src/ndk/scripts/stage.py > "$h/stage-$c.txt" 2>&1; then
    bad "stage.py staged the module with the $c link"
  else
    case "$c" in
      bad-link) want='bad link sqfscat -> unsquashfs (squashfs-tools)' ;;
      dead) want='link target not shipped: sqfscat -> alt-test-t' ;;
    esac
    if grep -qF "$want" "$h/stage-$c.txt"; then ok "stage.py stops on a $c link: $want"; else bad "stage.py $c link: $(tail -n 2 "$h/stage-$c.txt")"; fi
  fi
done
rm -rf "$h"
[ "$FAILS" -eq 0 ]
