# vim on Android: 'directory' (".,~/tmp,/var/tmp,/tmp") has no writable entry when the edited file's directory is
# not (adb shell starts in /), and the first change of a buffer then gives E303. ndk/module/vim/vimrc (the
# module's $VIM/vimrc) appends $ALT_VIM_SWAPDIR, which the vim wrappers (stage.py EXTRA_ENV) set.
#  1. the vimrc, with the host's vim in bwrap: read-only / and HOME, empty read-only /tmp and /var/tmp, cwd /;
#     sourced first and followed by defaults.vim as on a device without a user vimrc
#  2. the vim wrapper's lines under busybox ash (digtvbg.com:6000/home/alpine:latest): root gets the root-only tmp of the module (0700),
#     never with a planted symlink; other uids get their TMPDIR, also when they inherit root's value
. "$ALT_TESTS/lib.sh"
command -v vim >/dev/null || { echo "tests: missing host tool vim" >&2; exit 2; }
command -v docker >/dev/null || { echo "tests: missing host tool docker" >&2; exit 2; }
alt_need_image
h=$(alt_scratch) || exit 2
mkdir -p "$h/empty" "$h/out" "$h/swap"
vimrc="$ALT_TREE/ndk/module/vim/vimrc"
if [ ! -f "$vimrc" ]; then
  bad "no system vimrc ndk/module/vim/vimrc"
else
  for c in set unset; do
    if [ "$c" = set ]; then e=(env ALT_VIM_SWAPDIR="$h/swap"); else e=(env -u ALT_VIM_SWAPDIR); fi
    bwrap --ro-bind / / --dev /dev --proc /proc --ro-bind "$h/empty" /tmp --ro-bind "$h/empty" /var/tmp \
      --bind "$h/out" "$h/out" --bind "$h/swap" "$h/swap" --chdir / --setenv HOME "$h/empty" \
      "${e[@]}" vim -u DEFAULTS -i NONE -N --not-a-term --cmd "source $vimrc" -c 'call setline(1, "x")' \
      -c "redir! > $h/out/$c.txt | silent swapname | messages | silent echo 'dir=' . &directory | redir END" -c 'qa!' \
      </dev/null >/dev/null 2>&1
    case "$c:$(cat "$h/out/$c.txt" 2>/dev/null)" in
      set:*E303*) bad "vimrc: E303 with ALT_VIM_SWAPDIR set: $(tr '\n' ' ' < "$h/out/$c.txt")" ;;
      # the swap file name (swapname, written before the dir= line, which names ALT_VIM_SWAPDIR anyway)
      set:*"$h/swap/"*"dir="*) ok "vimrc: swap file in ALT_VIM_SWAPDIR when the cwd, ~/tmp, /var/tmp and /tmp are not writable" ;;
      unset:*E303*"dir=.,"*) case "$(cat "$h/out/$c.txt")" in
                               *"dir=.,"*",$h"*|*"dir=.,"*",//"*) bad "vimrc: 'directory' changed with ALT_VIM_SWAPDIR unset" ;;
                               *) ok "vimrc: without ALT_VIM_SWAPDIR 'directory' is vim's own (E303 as before)" ;;
                             esac ;;
      *) bad "vimrc ($c): $(tr '\n' ' ' < "$h/out/$c.txt" 2>/dev/null)" ;;
    esac
  done
  # a named file: the // of the vimrc names the swap file after the file's full path (% for /), so two files of the
  # same name in different directories do not share one swap file in ALT_VIM_SWAPDIR
  bwrap --ro-bind / / --dev /dev --proc /proc --ro-bind "$h/empty" /tmp --ro-bind "$h/empty" /var/tmp \
    --bind "$h/out" "$h/out" --bind "$h/swap" "$h/swap" --chdir / --setenv HOME "$h/empty" \
    env ALT_VIM_SWAPDIR="$h/swap" vim -u DEFAULTS -i NONE -N --not-a-term --cmd "source $vimrc" -c 'call setline(1, "x")' \
    -c "redir! > $h/out/named.txt | silent swapname | redir END" -c 'qa!' "$h/empty/f.txt" </dev/null >/dev/null 2>&1
  case "$(cat "$h/out/named.txt" 2>/dev/null)" in
    *"$h/swap/"*"%empty%f.txt.swp"*) ok "vimrc: full-path swap file name in ALT_VIM_SWAPDIR for a named file" ;;
    *) bad "vimrc (named file): $(tr '\n' ' ' < "$h/out/named.txt" 2>/dev/null)" ;;
  esac
fi

# the vim wrapper: stage.py's own wrapper lines in front of a stub that prints ALT_VIM_SWAPDIR and ALT_VIM_TMPDIR
# (the temporary directory of vim patch 0001: for root in /data/local/tmp only, never inherited)
python3 -I - "$ALT_TREE/ndk/scripts/stage.py" > "$h/vim" <<'PY' || { bad "cannot read wrapper lines from stage.py"; rm -rf "$h"; exit 1; }
import ast, sys
tree = ast.parse(open(sys.argv[1]).read())
names = {'ROOTDIR', 'ROOTTMP', 'TMPDIR_GUARD', 'TMPDIR_LINES', 'EXTRA_ENV'}
def wanted(n):
    if isinstance(n, ast.FunctionDef):
        return n.name == 'rootdir_ok'
    if isinstance(n, ast.Assign):
        t = n.targets[0]
        return getattr(t, 'id', '') in names or (isinstance(t, ast.Subscript) and getattr(t.value, 'id', '') == 'EXTRA_ENV')
    return False
body = [n for n in tree.body if wanted(n)]
ns = {'MODID': 'android-linux-tools', 'ALTDIR': '/system/etc/android-linux-tools'}
exec(compile(ast.Module(body=body, type_ignores=[]), sys.argv[1], 'exec'), ns)
print('\n'.join(['#!/bin/sh', 'ALTDIR=/system/etc/android-linux-tools'] + ns['TMPDIR_LINES'] + ns['EXTRA_ENV'].get('vim', []) +
                ['echo "swapdir=${ALT_VIM_SWAPDIR-unset} tmpdir=${ALT_VIM_TMPDIR-unset}"']))
PY
cat > "$h/run.sh" <<'SH'
umask 000
mkdir -p /data/local/tmp /system/bin && chmod 751 /data/local && chmod 1777 /data/local/tmp
ln -s /bin/sh /system/bin/sh
cp /w/vim /usr/local/bin/vim && chmod 755 /usr/local/bin/vim
R=/data/local/android-linux-tools
case "$1" in
  root) env -u TMPDIR vim; TMPDIR=/root ALT_VIM_TMPDIR=/data/local/tmp vim; echo "modes $(stat -c %a $R) $(stat -c %a $R/tmp)" ;;
  planted) mkdir -m 700 $R && ln -s /data/local/tmp $R/tmp; env -u TMPDIR vim ;;
  user) mkdir -m 777 /data/local/tmp/app; su -s /bin/sh nobody -c 'TMPDIR=/data/local/tmp/app vim' ;;
  inherited) su -s /bin/sh nobody -c 'ALT_VIM_SWAPDIR=/data/local/android-linux-tools/tmp ALT_VIM_TMPDIR=/data/local/android-linux-tools/tmp vim' ;;
esac
SH
for c in "root:swapdir=/data/local/android-linux-tools/tmp tmpdir=/data/local/android-linux-tools/tmp
swapdir=/data/local/android-linux-tools/tmp tmpdir=unset
modes 700 700" "planted:swapdir=unset tmpdir=unset" "user:swapdir=/data/local/tmp/app tmpdir=unset" "inherited:swapdir=/data/local/tmp tmpdir=unset"; do
  out=$(alt_drun "${c%%:*}" --network none -v "$h:/w:ro" "$ALT_IMAGE" sh /w/run.sh "${c%%:*}" 2>&1)
  if [ "$out" = "${c#*:}" ]; then ok "vim wrapper (${c%%:*}): $(echo "$out" | head -n 1)"; else bad "vim wrapper (${c%%:*}): $(echo "$out" | tr '\n' '|')"; fi
done
rm -rf "$h"
[ "$FAILS" -eq 0 ]
