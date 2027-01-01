# phone-test.sh (real script) as root under busybox ash (digtvbg.com:6000/home/alpine:latest, no network), with simulated device
# directories, a stub alt-list and a tmux wrapper made of stage.py's own wrapper lines in front of a stub tmux:
# the self-check must remove the tmux socket directory it created, also when TMPDIR points elsewhere, and must not
# write through links a shell user planted in /data/local/tmp.
. "$ALT_TESTS/lib.sh"
command -v docker >/dev/null || { echo "tests: missing host tool docker" >&2; exit 2; }
alt_need_image
h=$(alt_scratch) || exit 2
mkdir -p "$h/bin"
cp "$ALT_TREE/phone-test.sh" "$h/"
# tmux wrapper: the environment lines stage.py writes into every wrapper and the tmux ones (EXTRA_ENV)
python3 -I - "$ALT_TREE/ndk/scripts/stage.py" > "$h/bin/tmux" <<'PY' || { bad "cannot read wrapper lines from stage.py"; rm -rf "$h"; exit 1; }
import ast, sys
# the wrapper-line definitions of stage.py (module-level assignments and helper functions before the staging code),
# run on their own; TMPDIR_LINES (the TMPDIR lines of a wrapper) did not exist before the root-only TMPDIR guard
tree = ast.parse(open(sys.argv[1]).read())
names = {'ROOTDIR', 'ROOTTMP', 'TMPDIR_GUARD', 'TMPDIR_LINES', 'EXTRA_ENV'}
body = [n for n in tree.body if (isinstance(n, ast.Assign) and getattr(n.targets[0], 'id', '') in names)
        or (isinstance(n, ast.FunctionDef) and n.name == 'rootdir_ok')]
ns = {'MODID': 'android-linux-tools', 'ALTDIR': '/system/etc/android-linux-tools'}
exec(compile(ast.Module(body=body, type_ignores=[]), sys.argv[1], 'exec'), ns)
tmpdir = ns.get('TMPDIR_LINES') or [next(n.value for n in ast.walk(tree) if isinstance(n, ast.Constant)
                                         and isinstance(n.value, str) and n.value.startswith('[ -n "$TMPDIR" ] ||'))]
print('\n'.join(['#!/bin/sh', 'ALTDIR=/system/etc/android-linux-tools'] + tmpdir + ns['EXTRA_ENV']['tmux'] +
                ['exec /usr/local/bin/tmux.stub "$@"']))
PY
cat > "$h/bin/tmux.stub" <<'SH'
#!/bin/sh
# tmux stand-in: -L NAME new-session creates the socket in $TMUX_TMPDIR/tmux-UID like tmux, kill-server removes it
[ "$1" = -V ] && { echo "tmux 3.8a"; exit 0; }
[ "$1" = -L ] || exit 1
d="$TMUX_TMPDIR/tmux-$(id -u)"; s="$d/$2"
# like tmux (tmux.c make_label): create the socket directory, refuse a symlink or a directory of another uid
mkdir -p -m 700 "$d"; { [ -d "$d" ] && [ ! -L "$d" ] && [ -O "$d" ]; } || { echo "directory $d has unsafe permissions" >&2; exit 1; }
case "$3" in
  new-session) : > "$s" ;;
  ls) [ -e "$s" ] && echo "alttoolstest: 1 windows" ;;
  kill-server) rm -f "$s" ;;
esac
SH
printf '#!/bin/sh\n[ "$1" = -m ] && echo "tmux tmux -"\nexit 0\n' > "$h/bin/alt-list"
cat > "$h/inside.sh" <<'SH'
mkdir -p /data/adb/modules/android-linux-tools /data/local/tmp/apptmp /system/bin
echo version=v0.0-r1 > /data/adb/modules/android-linux-tools/module.prop
ln -s /bin/sh /system/bin/sh
cp /w/bin/* /usr/local/bin/ && chmod 755 /usr/local/bin/*
TMPDIR=/data/local/tmp/apptmp sh /w/phone-test.sh > /phone-test.out 2>&1
grep -E '^(PASS|FAIL) tmux-session' /phone-test.out
for d in /data/local/tmp/apptmp/tmux-0 /data/local/tmp/tmux-0 /data/local/android-linux-tools/tmp/tmux-0; do [ -e "$d" ] && echo "LEFT $d"; done
echo end
SH
out=$(alt_drun inside --network none -v "$h:/w:ro" "$ALT_IMAGE" sh /w/inside.sh 2>&1)
case "$out" in
  *"PASS tmux-session"*) ok "phone-test tmux-session ran with the stub" ;;
  *) bad "phone-test tmux-session did not run: $out" ;;
esac
case "$out" in
  *LEFT*) bad "tmux socket directory left behind: $(echo "$out" | grep LEFT | tr '\n' ' ')" ;;
  *end*) ok "phone-test removed the tmux socket directory it created" ;;
  *) bad "no result: $out" ;;
esac

# /data/local/tmp belongs to the shell user: links planted there for the pids the root run may get must not make
# root write through them; the same for the non-root run (--nonroot) and its TMPDIR. The links are planted for the
# pid of the shell that then execs phone-test.sh, so the script's $$ is exactly the planted pid.
cat > "$h/plant.sh" <<'SH'
s=/system/etc/android-linux-tools/share/android-linux-tools
mkdir -p /data/adb/modules/android-linux-tools /data/local/tmp /system/bin /victim "$s"
echo version=v0.0-r1 > /data/adb/modules/android-linux-tools/module.prop
printf '{\n "version": "v0.0-r1"\n}\n' > "$s/MANIFEST.json"
ln -s /bin/sh /system/bin/sh
cp /w/bin/* /usr/local/bin/ && chmod 755 /usr/local/bin/*
sh -c 'ln -s /victim "/data/local/tmp/alttoolstest.$$"
ln -s /victim/kconfig "/data/local/tmp/.alt-phone-test-kconfig.$$"
ln -s /victim "/data/local/tmp/alttoolstest-nr.$$"
exec sh /w/phone-test.sh "$@" > /phone-test.out 2>&1' sh "$@"
grep -E '^(TOTAL|NONROOT) ' /phone-test.out
echo "left:$(find /data/local/tmp /data/local/android-linux-tools/tmp -maxdepth 1 -name 'alttoolstest*' -type d 2>/dev/null | tr '\n' ' ')"
echo "victim:$(ls -A /victim | tr '\n' ' ')"
SH
for mode in root --nonroot; do
  arg=; [ "$mode" = root ] || arg=$mode
  out=$(alt_drun "plant${arg}" --network none -v "$h:/w:ro" "$ALT_IMAGE" sh /w/plant.sh $arg 2>&1)
  case "$out" in
    *" pass="*"left:"$'\n'"victim:") ok "phone-test ($mode) wrote nothing through links planted in /data/local/tmp" ;;
    *"victim:"?*) bad "phone-test ($mode) wrote through planted links: $(echo "$out" | grep victim)" ;;
    *) bad "planted-link run ($mode) gave no result or left a work dir: $out" ;;
  esac
done

# TERM in the middle of the root run, also after the reader of its output has gone, and a closed output alone
# (SIGPIPE on the next line): the self-check must clean up (work directory, tmux test socket) and exit 128+signal.
# The tmux stub signals "ready" through a fifo from inside `tmux ls` (after the socket exists) and then blocks on a
# second fifo; the harness closes the output and/or sends TERM, then releases the stub. No sleeps, no polling;
# every container is bounded and removed by name (alt_drun).
mkdir -p "$h/sig"
cat > "$h/sig/tmux.stub" <<'SH'
#!/bin/sh
[ "$1" = -V ] && { echo "tmux 3.8a"; exit 0; }
[ "$1" = -L ] || exit 1
d="$TMUX_TMPDIR/tmux-$(id -u)"; s="$d/$2"
# like tmux (tmux.c make_label): create the socket directory, refuse a symlink or a directory of another uid
mkdir -p -m 700 "$d"; { [ -d "$d" ] && [ ! -L "$d" ] && [ -O "$d" ]; } || { echo "directory $d has unsafe permissions" >&2; exit 1; }
case "$3" in
  new-session) : > "$s" ;;
  ls) echo ready > /ready; read -r x < /block; [ -e "$s" ] && echo "alttoolstest: 1 windows" ;;
  kill-server) rm -f "$s" ;;
esac
SH
cat > "$h/sig/run.sh" <<'SH'
# one stream: docker carries stdout and stderr apart, and the shell's "Terminated" for the reader could arrive last
exec 2>&1
mkdir -p /data/adb/modules/android-linux-tools /data/local/tmp /system/bin
echo version=v0.0-r1 > /data/adb/modules/android-linux-tools/module.prop
ln -s /bin/sh /system/bin/sh
cp /w/bin/* /usr/local/bin/ && cp /w/sig/tmux.stub /usr/local/bin/tmux.stub && chmod 755 /usr/local/bin/*
mkfifo /ready /block /out
cat /out > /phone-test.out &
reader=$!
sh /w/phone-test.sh > /out 2>&1 &
pid=$!
read -r x < /ready
case "$1" in term-closed|closed) kill "$reader"; wait "$reader" ;; esac
case "$1" in term|term-closed) kill -TERM "$pid" ;; esac
echo go > /block
wait "$pid"
echo "rc=$?"
echo "left:$(find /data/local/tmp /data/local/android-linux-tools/tmp -mindepth 1 -maxdepth 1 2>/dev/null | tr '\n' ' ')"
SH
for c in term:143 term-closed:143 closed:141; do
  out=$(alt_drun "sig-${c%:*}" --network none -v "$h:/w:ro" "$ALT_IMAGE" sh /w/sig/run.sh "${c%:*}" 2>&1)
  case "$out" in
    *"rc=${c#*:}"$'\n'"left:") ok "phone-test ${c%:*}: exit ${c#*:}, work directory and tmux socket removed" ;;
    *) bad "phone-test ${c%:*}: $(echo "$out" | tr '\n' ' ')" ;;
  esac
done

# the tmux cleanup of the root run must not act through a tmux-0 it does not own (the caller set TMUX_TMPDIR to
# /data/local/tmp): a symlink to a root-owned victim directory (caught by ! -L) and a real directory of another uid
# (caught by -O), each holding a file named alttoolstest, keep that file
cat > "$h/tmuxdir.sh" <<'SH'
mkdir -p /data/adb/modules/android-linux-tools /data/local/tmp /system/bin /victim
echo version=v0.0-r1 > /data/adb/modules/android-linux-tools/module.prop
ln -s /bin/sh /system/bin/sh
cp /w/bin/* /usr/local/bin/ && chmod 755 /usr/local/bin/*
echo keep > /victim/alttoolstest
case "$1" in
  symlink) ln -s /victim /data/local/tmp/tmux-0; f=/victim/alttoolstest ;;
  foreign) mkdir -m 700 /data/local/tmp/tmux-0; echo keep > /data/local/tmp/tmux-0/alttoolstest
           chown -R 2000:2000 /data/local/tmp/tmux-0; f=/data/local/tmp/tmux-0/alttoolstest ;;
esac
TMUX_TMPDIR=/data/local/tmp sh /w/phone-test.sh > /phone-test.out 2>&1
grep -q '^TOTAL ' /phone-test.out && echo "ran"
[ -f "$f" ] && echo "kept $f" || echo "removed $f"
SH
for c in symlink foreign; do
  out=$(alt_drun "tmuxdir-$c" --network none -v "$h:/w:ro" "$ALT_IMAGE" sh /w/tmuxdir.sh "$c" 2>&1)
  case "$out" in
    "ran"$'\n'"kept "*) ok "phone-test tmux cleanup leaves a $c tmux-0 alone" ;;
    *) bad "phone-test tmux cleanup ($c tmux-0): $(echo "$out" | tr '\n' ' ')" ;;
  esac
done

# the root run's work directory is under the root-only /data/local/android-linux-tools/tmp, not in /data/local/tmp
# (where the shell user could rename it). Inspected mid-run while the stub tmux blocks in `tmux ls` (fifos, no
# sleeps): the work directory, nothing named alttoolstest* in /data/local/tmp, both levels 0700 under umask 000
# (phone-test.sh makes them first), and another uid (nobody here) can neither list nor rename in there. (A planted
# symlink for the tmp level: the workdir case at the end.) The non-root run that inherited the root-only TMPDIR (not
# writable for it) works in /data/local/tmp.
cat > "$h/sig/where.sh" <<'SH'
umask 000
mkdir -p /data/adb/modules/android-linux-tools /data/local/tmp /system/bin && chmod 751 /data/local && chmod 1771 /data/local/tmp
echo version=v0.0-r1 > /data/adb/modules/android-linux-tools/module.prop
ln -s /bin/sh /system/bin/sh
cp /w/bin/* /usr/local/bin/ && cp /w/sig/tmux.stub /usr/local/bin/tmux.stub && chmod 755 /usr/local/bin/*
R=/data/local/android-linux-tools/tmp
mkfifo /ready /block
env -u TMPDIR sh /w/phone-test.sh > /phone-test.out 2>&1 &
pid=$!
read -r x < /ready
for d in $R/alttoolstest.* /data/local/tmp/alttoolstest.*; do [ -d "$d" ] && echo "work $(readlink -f "$d" | sed 's/\.[^.]*$//')"; done | sort -u
echo "modes $(stat -c %a /data/local/android-linux-tools) $(stat -c %a $R)"
su -s /bin/sh nobody -c "ls $R >/dev/null 2>&1 && echo 'nobody can list'; mv $R/alttoolstest.* /data/local/tmp/x 2>/dev/null && echo 'nobody renamed'"
echo go > /block
wait "$pid"
echo "left:$(find /data/local/tmp $R/ -mindepth 1 -maxdepth 1 -name 'alttoolstest*' 2>/dev/null | tr '\n' ' ')"
SH
out=$(alt_drun where --network none -v "$h:/w:ro" "$ALT_IMAGE" sh /w/sig/where.sh 2>&1)
want="work /data/local/android-linux-tools/tmp/alttoolstest
modes 700 700
left:"
if [ "$out" = "$want" ]; then ok "phone-test root work directory"; else bad "phone-test root work directory: $(echo "$out" | tr '\n' '|')"; fi
cat > "$h/nrinh.sh" <<'SH'
s=/system/etc/android-linux-tools/share/android-linux-tools
mkdir -p /data/adb/modules/android-linux-tools /data/local/android-linux-tools/tmp /data/local/tmp /system/bin "$s"
chmod 751 /data/local && chmod 700 /data/local/android-linux-tools /data/local/android-linux-tools/tmp && chmod 1777 /data/local/tmp
printf '{\n "version": "v0.0-r1"\n}\n' > "$s/MANIFEST.json"
ln -s /bin/sh /system/bin/sh
cp /w/bin/* /usr/local/bin/ && chmod 755 /usr/local/bin/*
cp /w/phone-test.sh /pt.sh && chmod 644 /pt.sh
su -s /bin/sh nobody -c 'TMPDIR=/data/local/android-linux-tools/tmp sh /pt.sh --nonroot' > /nr.out 2>&1
grep -E 'wrappers.*cannot write|^NONROOT ' /nr.out | sed 's/pass=.*//'
grep -q '^NONROOT ' /nr.out || tail -n 5 /nr.out
SH
out=$(alt_drun nrinh --network none -v "$h:/w:ro" "$ALT_IMAGE" sh /w/nrinh.sh 2>&1)
case "$out" in
  "NONROOT ") ok "phone-test --nonroot with an inherited root-only TMPDIR works in /data/local/tmp" ;;
  *) bad "phone-test --nonroot inherited TMPDIR: $(echo "$out" | tr '\n' '|')" ;;
esac

# version/usage checks of the v2.4, v2.5, v2.7 and v2.8 commands: each command is a stub that accepts only the arguments the check
# must pass and prints the banner the program prints there (made from each print site of the pinned sources; a
# banner built from argv[0] carries the wrapper's libexec path). Every check must PASS. tldr: in the non-root part.
L=/system/etc/android-linux-tools/libexec
mkdir -p "$h/ver/bin"
python3 -I - "$h/ver/bin" "$L" <<'PY' || { bad "cannot write the banner stubs"; rm -rf "$h"; exit 1; }
import os, sys
d, L = sys.argv[1:]
table = [  # tool | arguments | banner (\n separates lines; > prefix: stderr) | exit code
    ('nmap', '--version', 'Nmap version 7.993 ( https://nmap.org )', 0),
    ('nping', '--version', '\nNping version 0.7.993 ( https://nmap.org/nping )', 0),
    ('openssl', 'version', 'OpenSSL 3.5.10 1 Dec 2026 (Library: OpenSSL 3.5.10 1 Dec 2026)', 0),
    ('dropbear', '-r /dev/null -V', '>Dropbear v2026.95', 0),
    ('dbclient', '-V', '>Dropbear v2026.95', 0),
    ('ssh', '-V', '>Dropbear v2026.95', 0),
    ('dropbearkey', '', '>Usage: %s/dropbearkey -t <type> -f <filename> [-s bits]' % L, 1),
    ('dropbearconvert', '', '>All arguments must be specified\n>Usage: %s/dropbearconvert <inputtype> <outputtype> <inputfile> <outputfile>' % L, 1),
    ('iw', '--version', 'iw version 6.17', 0),
    ('gdbserver', '--version', 'GNU gdbserver (GDB) 18.1\nCopyright (C) 2026 Free Software Foundation, Inc.', 0),
    ('ltrace', '-V', 'ltrace 0.8.1', 0),
    ('fio', '--version', 'fio-3.43', 0),
] + [(t, '--version', '%s (elfutils) 0.197' % t, 0) for t in ('eu-stack', 'eu-readelf', 'eu-nm', 'eu-unstrip', 'eu-addr2line')] \
  + [(t, '--version', 'GNU %s (GNU Binutils) 2.47' % t, 0) for t in ('objdump', 'nm', 'addr2line', 'readelf', 'strings')] + [
    ('patchelf', '--version', 'patchelf 0.19.3', 0),
    ('dtc', '-v', 'Version: DTC 1.8.1', 0),
] + [(t, '-V', 'Version: DTC 1.8.1', 0) for t in ('fdtdump', 'fdtget', 'fdtput', 'fdtoverlay')] \
  + [(t, '-V', '%s (erofs-utils) 1.9.4' % t, 0) for t in ('mkfs.erofs', 'fsck.erofs', 'dump.erofs')] + [
    ('mksquashfs', '-version', 'mksquashfs version 4.7.5 (2026/03/01)', 0),
    ('unsquashfs', '-version', 'unsquashfs version 4.7.5 (2026/03/01)', 0),
    ('fatrace', '-h', 'Usage: fatrace [options...] [--] [DIR...]', 0),
    ('ecapture', '--version', 'ecapture version:\tecap_android_arm64:v2.12.2:6.18.69', 0),
    ('zip', '-h', 'Copyright (c) 1990-2008 Info-ZIP - Type \'zip "-L"\' for software license.\nZip 3.0 (July 5th 2008). Usage:', 0),
    ('unzip', '', 'UnZip 6.00 of 20 April 2009, by Info-ZIP.  Maintained by C. Spieler.  Send', 0),
    ('7zz', '', '\n7-Zip (z) 26.06 (arm64) : Copyright (c) 1999-2026 Igor Pavlov : 2026-11-06', 0),
    ('vim', '--version', 'VIM - Vi IMproved 9.2 (2026 Feb 14)', 0),
    ('zsh', '--version', 'zsh 5.9.3 (aarch64-unknown-linux-android)', 0),
    ('mosh-server', '--version', 'mosh-server (mosh 1.4.0) [build mosh 1.4.0]', 0),
    ('mosh-client', '--version', 'mosh-client (mosh 1.4.0) [build mosh 1.4.0]', 0),
] + [(t, '-V', 'exfatprogs version : 1.4.5 (2026-11-18)', 1 if t == 'mkfs.exfat' else 0)
     for t in ('mkfs.exfat', 'fsck.exfat', 'tune.exfat', 'exfatlabel', 'dump.exfat')] + [
    ('mkfs.fat', '--help', 'mkfs.fat 4.2 (2021-01-31)\n>Usage: mkfs.fat [OPTIONS] TARGET [BLOCKS]', 1),
    ('fsck.fat', '--help', '>Usage: %s/fsck.fat [OPTIONS] DEVICE' % L, 0),
    ('fatlabel', '-V', 'fatlabel 4.2 (2021-01-31)', 0),
    ('tldr', '--help', 'tealdeer 1.9.1: A fast TLDR client', 0),
    ('perf', '--version', 'perf version 6.18.69', 0),
    ('stress-ng', '--version', 'stress-ng, version 0.22.03 (clang 21.0.0, aarch64 Linux) \U0001F4BB\U0001F525', 0),
    ('trace-cmd', '-h', '\ntrace-cmd version 3.4.0 (not-a-git-repo)\n\nusage:\n  trace-cmd [COMMAND] ...', 255),
]
with open(os.path.join(d, 'alt-list'), 'w') as f:
    f.write('#!/bin/sh\n[ "$1" = -m ] || exit 0\n' + ''.join('echo "%s %s -"\n' % (t, t) for t, _, _, _ in table))
with open(os.path.join(d, 'labels'), 'w') as f:
    f.write(''.join(t + '\n' for t, _, _, _ in table))
for t, args, banner, rc in table:
    out = []
    for l in banner.split('\n'):
        q = "'" + l.lstrip('>').replace("'", "'\\''") + "'"
        out.append('printf "%%s\\n" %s%s' % (q, ' >&2' if l.startswith('>') else ''))
    with open(os.path.join(d, t), 'w') as f:
        f.write('#!/bin/sh\n[ "$*" = %s ] || { echo "unexpected arguments: $*"; exit 1; }\n%s\nexit %d\n'
                % ("'" + args + "'", '\n'.join(out), rc))
PY
cat > "$h/ver/run.sh" <<'SH'
s=/system/etc/android-linux-tools/share/android-linux-tools
mkdir -p /data/adb/modules/android-linux-tools /data/local/tmp /system/bin "$s"
echo version=v0.0-r1 > /data/adb/modules/android-linux-tools/module.prop
printf '{\n "version": "v0.0-r1"\n}\n' > "$s/MANIFEST.json"
ln -s /bin/sh /system/bin/sh
for f in /w/ver/bin/*; do cp "$f" /usr/local/bin/; done
chmod 755 /usr/local/bin/*
sh /w/phone-test.sh > /root.out 2>&1
sh /w/phone-test.sh --nonroot > /nr.out 2>&1
while read -r t; do
  if [ "$t" = tldr ]; then grep -q '^PASS uid0:tldr-help$' /nr.out && echo "pass $t" || echo "miss $t: $(grep 'tldr' /nr.out | head -n 1)"
  else grep -qx "PASS $t" /root.out && echo "pass $t" || echo "miss $t: $(grep -E "^(FAIL|SKIP) $t( |$)" /root.out | head -n 1)"; fi
done < /w/ver/bin/labels
SH
out=$(alt_drun ver --network none -v "$h:/w:ro" "$ALT_IMAGE" sh /w/ver/run.sh 2>&1)
n=$(echo "$out" | grep -c '^pass ')
if [ "$n" -gt 0 ] && ! echo "$out" | grep -qv '^pass '; then
  ok "phone-test: $n version/usage checks of the v2.4, v2.5, v2.7 and v2.8 commands pass on their banners"
else
  bad "phone-test version checks: $(echo "$out" | grep -v '^pass ' | head -n 8 | tr '\n' '|')"
fi
# root run with an unusable root-only work directory ($ALTROOT/tmp a symlink into /data/local/tmp): the self-check
# stops with exit 2 and the reason, runs no check and makes no work directory in /data/local/tmp (where the shell
# user could swap it for a symlink mid-run)
cat > "$h/workdir.sh" <<'SH'
mkdir -p /data/adb/modules/android-linux-tools /data/local/tmp /system/bin
echo version=v0.0-r1 > /data/adb/modules/android-linux-tools/module.prop
ln -s /bin/sh /system/bin/sh
cp /w/bin/* /usr/local/bin/ && chmod 755 /usr/local/bin/*
mkdir -m 700 /data/local/android-linux-tools && ln -s /data/local/tmp /data/local/android-linux-tools/tmp
sh /w/phone-test.sh > /phone-test.out 2>&1
echo "rc=$?"
grep -E '^(TOTAL |cannot use )' /phone-test.out
echo "left:$(find /data/local/tmp -mindepth 1 -maxdepth 1 2>/dev/null | tr '\n' ' ')"
SH
out=$(alt_drun workdir --network none -v "$h:/w:ro" "$ALT_IMAGE" sh /w/workdir.sh 2>&1)
case "$out" in
  "rc=2"$'\n'"cannot use /data/local/android-linux-tools/tmp for the work directory"*$'\n'"left:") ok "phone-test root run stops (exit 2) when its root-only work directory is unusable" ;;
  *) bad "phone-test root run with an unusable work directory: $(echo "$out" | tr '\n' ' ')" ;;
esac
rm -rf "$h"
[ "$FAILS" -eq 0 ]
