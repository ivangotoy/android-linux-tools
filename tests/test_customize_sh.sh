# ndk/module/customize.sh (real script) as root under busybox ash (digtvbg.com:6000/home/alpine:latest, no network) with a simulated device
# binary /system/bin/ip: the wrapper "ip" must become "ip-ng"; when that rename fails (system/bin of the module is
# read-only) the install must stop with abort naming the tool, never keep a wrapper that shadows the device binary.
. "$ALT_TESTS/lib.sh"
command -v docker >/dev/null || { echo "tests: missing host tool docker" >&2; exit 2; }
alt_need_image
h=$(alt_scratch) || exit 2
# the API level of the build (ndk/lib/env.sh), which ndk/scripts/stage.py writes into the staged customize.sh
api=$(sed -n 's/^API=//p' "$ALT_TREE/ndk/lib/env.sh")
# mod_tree: module tree with customize.sh (API level written in like stage.py does), module.prop and the wrappers ip and jq
mod_tree() {
  mkdir -p "$1/system/bin" "$1/system/etc/android-linux-tools/libexec"
  sed "s/@API@/$api/" "$ALT_TREE/ndk/module/customize.sh" > "$1/customize.sh"
  echo version=v0.0-r1 > "$1/module.prop"
  for w in ip jq; do printf '#!/system/bin/sh\nALTDIR=/system/etc/android-linux-tools\nexec "$ALTDIR/libexec/%s" "$@"\n' "$w" > "$1/system/bin/$w"; done
}
# run.sh [manager]: "manager" defines ui_print and abort like the root managers do (abort removes MODPATH)
cat > "$h/run.sh" <<'SH'
# hand the module tree back to the calling user (customize.sh chowns to 0:0 like on a device)
trap 'chown -R "$ALT_OWNER" /mod 2>/dev/null' EXIT
mkdir -p /system/bin && printf '#!/bin/sh\n' > /system/bin/ip && chmod 755 /system/bin/ip
if [ "$1" = manager ]; then
  ui_print() { echo "$1"; }
  abort() { ui_print "$1"; rm -rf "$MODPATH" 2>/dev/null; echo "ABORTED"; exit 1; }
fi
MODPATH=/mod
. /mod/customize.sh
echo "END bin:$(ls /mod/system/bin | tr '\n' ' ')"
SH
mod_tree "$h/ok"
out=$(alt_drun rename --network none -e ALT_OWNER="$(id -u):$(id -g)" -v "$h/run.sh:/run.sh:ro" -v "$h/ok:/mod" "$ALT_IMAGE" sh /run.sh manager 2>&1)
case "$out" in
  *"END bin:ip-ng jq "*) ok "customize.sh renames ip to ip-ng when the device has ip" ;;
  *) bad "customize.sh rename: $(echo "$out" | tr '\n' ' ')" ;;
esac
for mode in manager fallback; do
  mod_tree "$h/ro-$mode"
  out=$(alt_drun "ro-$mode" --network none -e ALT_OWNER="$(id -u):$(id -g)" -v "$h/run.sh:/run.sh:ro" -v "$h/ro-$mode:/mod" \
    -v "$h/ro-$mode/system/bin:/mod/system/bin:ro" "$ALT_IMAGE" sh /run.sh "$mode" 2>&1; echo "rc=$?")
  case "$out" in
    *END*) bad "customize.sh ($mode abort) went on after a failed rename: $(echo "$out" | tr '\n' ' ')" ;;
    *"cannot rename ip to ip-ng (device has /system/bin/ip)"*"rc=1") ok "customize.sh ($mode abort) stops the install when the rename of ip fails" ;;
    *) bad "customize.sh ($mode abort) failed rename: $(echo "$out" | tr '\n' ' ')" ;;
  esac
  # the abort message itself carries mv's error: a root manager may show only what abort prints, not stderr
  if printf '%s\n' "$out" | grep 'cannot rename ip to ip-ng' | grep -q 'Read-only file system'; then
    ok "customize.sh ($mode abort): the abort message names mv's error"
  else
    bad "customize.sh ($mode abort): the abort message lacks mv's error: $(printf '%s\n' "$out" | grep 'cannot rename')"
  fi
done
# the rename map (alt-list reads it) cannot be replaced after the renames (here: the map file is a mount point, so
# the final mv fails): the install must stop, not finish with the build-time map that names no rename
mod_tree "$h/map"
m=system/etc/android-linux-tools/etc/alt-tools.map
mkdir -p "$h/map/${m%/*}" && echo "ip ip -" > "$h/map/$m"
out=$(alt_drun map --network none -e ALT_OWNER="$(id -u):$(id -g)" -v "$h/run.sh:/run.sh:ro" -v "$h/map:/mod" \
  -v "$h/map/$m:/mod/$m:ro" "$ALT_IMAGE" sh /run.sh manager 2>&1; echo "rc=$?")
case "$out" in
  *END*) bad "customize.sh went on after the rename map could not be written: $(echo "$out" | tr '\n' ' ')" ;;
  *"cannot write /mod/$m: "*"ABORTED"*"rc=1") ok "customize.sh stops the install when the rename map cannot be written" ;;
  *) bad "customize.sh unwritable rename map: $(echo "$out" | tr '\n' ' ')" ;;
esac
# a line of the new map cannot be written (here: alt-tools.map.new is /dev/full, so every append fails with ENOSPC)
mod_tree "$h/full"
mkdir -p "$h/full/${m%/*}" && ln -s /dev/full "$h/full/$m.new"
out=$(alt_drun full --network none -e ALT_OWNER="$(id -u):$(id -g)" -v "$h/run.sh:/run.sh:ro" -v "$h/full:/mod" \
  "$ALT_IMAGE" sh /run.sh manager 2>&1; echo "rc=$?")
case "$out" in
  *END*) bad "customize.sh went on after a line of the rename map could not be written: $(echo "$out" | tr '\n' ' ')" ;;
  *"cannot write /mod/$m.new; not installing"*"ABORTED"*"rc=1") ok "customize.sh stops the install when a line of the rename map cannot be written" ;;
  *) bad "customize.sh rename map line not written: $(echo "$out" | tr '\n' ' ')" ;;
esac

# the new rename map cannot be created at all (the module's etc directory is read-only): abort with the reason, before
# any rename, not a shell that exits without abort's message and cleanup
mod_tree "$h/roetc"
mkdir -p "$h/roetc/${m%/*}"
out=$(alt_drun roetc --network none -e ALT_OWNER="$(id -u):$(id -g)" -v "$h/run.sh:/run.sh:ro" -v "$h/roetc:/mod" \
  -v "$h/roetc/${m%/*}:/mod/${m%/*}:ro" "$ALT_IMAGE" sh /run.sh manager 2>&1; echo "rc=$?")
case "$out" in
  *END*|*renamed*) bad "customize.sh went on after the rename map could not be created: $(echo "$out" | tr '\n' ' ')" ;;
  *"cannot write /mod/$m.new: "*"Read-only file system"*"; not installing"*"ABORTED"*"rc=1") ok "customize.sh stops the install with abort when the rename map cannot be created" ;;
  *) bad "customize.sh rename map not created: $(echo "$out" | tr '\n' ' ')" ;;
esac

# ARCH and API from the root manager: a device that is not arm64, or below the API level of the build, stops the
# install with abort naming the device's value and the requirement; arm64 at the build's API level installs
guard() {
  mod_tree "$h/$1"
  alt_drun "$1" --network none -e ALT_OWNER="$(id -u):$(id -g)" -e ARCH="$2" -e API="$3" -v "$h/run.sh:/run.sh:ro" \
    -v "$h/$1:/mod" "$ALT_IMAGE" sh /run.sh manager 2>&1; echo "rc=$?"
}
out=$(guard arch-x64 x64 "$api")
case "$out" in
  *END*) bad "customize.sh installed on ARCH=x64: $(echo "$out" | tr '\n' ' ')" ;;
  *"! device architecture x64: this module needs arm64 (aarch64); not installing"*"ABORTED"*"rc=1") ok "customize.sh stops the install on ARCH=x64" ;;
  *) bad "customize.sh ARCH=x64: $(echo "$out" | tr '\n' ' ')" ;;
esac
out=$(guard api-low arm64 $((api - 1)))
case "$out" in
  *END*) bad "customize.sh installed on API $((api - 1)): $(echo "$out" | tr '\n' ' ')" ;;
  *"! Android API level $((api - 1)): this module needs API level $api or newer; not installing"*"ABORTED"*"rc=1") ok "customize.sh stops the install below API $api" ;;
  *) bad "customize.sh API $((api - 1)): $(echo "$out" | tr '\n' ' ')" ;;
esac
# each check on its own: no ARCH (skipped) with a low API still stops the install
out=$(guard api-only "" $((api - 1)))
case "$out" in
  *"! Android API level $((api - 1)): "*"ABORTED"*"rc=1") ok "customize.sh checks API when ARCH is not set" ;;
  *) bad "customize.sh API $((api - 1)) without ARCH: $(echo "$out" | tr '\n' ' ')" ;;
esac
out=$(guard api-ok arm64 "$api")
case "$out" in
  *"END bin:ip-ng jq "*"rc=0") ok "customize.sh installs on ARCH=arm64 API $api" ;;
  *) bad "customize.sh ARCH=arm64 API $api: $(echo "$out" | tr '\n' ' ')" ;;
esac

# multi-call programs: the ZIP ships fsck.f2fs once and lists its other names in etc/alt-links; customize.sh makes
# each a hardlink of it in libexec (same inode) before set_perm_recursive (mode 0755 on every name), with the
# managers' abort and with the fallback. A target that is missing or a libexec where ln fails (read-only) stops the
# install with ln's own error in abort's message, never an install with a dead name; so does an etc/alt-links that is
# not a readable file.
lx=system/etc/android-linux-tools/libexec
link_tree() {
  mod_tree "$1"
  mkdir -p "$1/system/etc/android-linux-tools/etc"
  printf '#!/bin/sh\necho f2fs\n' > "$1/$lx/fsck.f2fs" && chmod 644 "$1/$lx/fsck.f2fs"
  printf '%s\n' "$2" > "$1/system/etc/android-linux-tools/etc/alt-links"
}
cat > "$h/links.sh" <<'SH'
. /run.sh "$1"
cd /mod/system/etc/android-linux-tools/libexec && for f in *; do echo "file $f $(stat -c '%i %a' "$f")"; done
SH
for mode in manager fallback; do
  link_tree "$h/ln-$mode" 'dump.f2fs fsck.f2fs
resize.f2fs fsck.f2fs'
  out=$(alt_drun "ln-$mode" --network none -e ALT_OWNER="$(id -u):$(id -g)" -v "$h/run.sh:/run.sh:ro" -v "$h/links.sh:/links.sh:ro" \
    -v "$h/ln-$mode:/mod" "$ALT_IMAGE" sh /links.sh "$mode" 2>&1; echo "rc=$?")
  ino=$(printf '%s\n' "$out" | sed -n 's/^file fsck\.f2fs \([0-9]*\) 755$/\1/p')
  if [ -n "$ino" ] && printf '%s\n' "$out" | grep -qx "file dump.f2fs $ino 755" && printf '%s\n' "$out" | grep -qx "file resize.f2fs $ino 755" &&
     [ "$(printf '%s\n' "$out" | grep -c '^file ')" = 3 ] && printf '%s\n' "$out" | grep -q '^END ' && printf '%s\n' "$out" | grep -q '2 program name(s) linked'; then
    ok "customize.sh ($mode) links dump.f2fs and resize.f2fs to fsck.f2fs (same inode, mode 0755)"
  else
    bad "customize.sh ($mode) links: $(echo "$out" | tr '\n' ' ')"
  fi
  link_tree "$h/ln-miss-$mode" 'sqfscat unsquashfs'
  out=$(alt_drun "ln-miss-$mode" --network none -e ALT_OWNER="$(id -u):$(id -g)" -v "$h/run.sh:/run.sh:ro" \
    -v "$h/ln-miss-$mode:/mod" "$ALT_IMAGE" sh /run.sh "$mode" 2>&1; echo "rc=$?")
  case "$out" in
    *END*) bad "customize.sh ($mode) went on with a link whose target is missing: $(echo "$out" | tr '\n' ' ')" ;;
    *"! cannot link libexec/sqfscat to libexec/unsquashfs: ln: "*"No such file or directory; not installing"*"rc=1") ok "customize.sh ($mode) stops the install when a link target is missing (ln's error in the message)" ;;
    *) bad "customize.sh ($mode) missing link target: $(echo "$out" | tr '\n' ' ')" ;;
  esac
  link_tree "$h/ln-ro-$mode" 'dump.f2fs fsck.f2fs'
  out=$(alt_drun "ln-ro-$mode" --network none -e ALT_OWNER="$(id -u):$(id -g)" -v "$h/run.sh:/run.sh:ro" \
    -v "$h/ln-ro-$mode:/mod" -v "$h/ln-ro-$mode/$lx:/mod/$lx:ro" "$ALT_IMAGE" sh /run.sh "$mode" 2>&1; echo "rc=$?")
  case "$out" in
    *END*) bad "customize.sh ($mode) went on after a failed ln: $(echo "$out" | tr '\n' ' ')" ;;
    *"! cannot link libexec/dump.f2fs to libexec/fsck.f2fs: ln: "*"Read-only file system; not installing"*"rc=1") ok "customize.sh ($mode) stops the install when ln fails (read-only libexec, ln's error in the message)" ;;
    *) bad "customize.sh ($mode) failed ln: $(echo "$out" | tr '\n' ' ')" ;;
  esac
  link_tree "$h/ln-dir-$mode" 'dump.f2fs fsck.f2fs'
  rm "$h/ln-dir-$mode/system/etc/android-linux-tools/etc/alt-links" && mkdir "$h/ln-dir-$mode/system/etc/android-linux-tools/etc/alt-links"
  out=$(alt_drun "ln-dir-$mode" --network none -e ALT_OWNER="$(id -u):$(id -g)" -v "$h/run.sh:/run.sh:ro" \
    -v "$h/ln-dir-$mode:/mod" "$ALT_IMAGE" sh /run.sh "$mode" 2>&1; echo "rc=$?")
  case "$out" in
    *END*) bad "customize.sh ($mode) went on with etc/alt-links a directory: $(echo "$out" | tr '\n' ' ')" ;;
    *"! cannot read "*"/etc/alt-links; not installing"*"rc=1") ok "customize.sh ($mode) stops the install when etc/alt-links is not a readable file (a directory)" ;;
    *) bad "customize.sh ($mode) etc/alt-links a directory: $(echo "$out" | tr '\n' ' ')" ;;
  esac
done

# the fallback abort (installer without abort) removes MODPATH like the managers' abort, but only a real directory
# holding this module's module.prop (also when given with a trailing slash): "", "/", "//", a symlink (also with a
# trailing slash), a dir without module.prop and a dir with another module's id are left alone. The fallback is taken from customize.sh (everything before the
# MODPATH check) and called directly, each call in its own subshell.
sed '/^\[ -n "\$MODPATH" \]/,$d' "$ALT_TREE/ndk/module/customize.sh" > "$h/fallback.sh"
cat > "$h/abort.sh" <<'SH'
. /w/fallback.sh
p='id=android-linux-tools'
mkdir -p /m1 /m2 /m3 /m4 /m5 && echo "$p" > /m1/module.prop && echo id=other-module > /m3/module.prop
echo "$p" > /m4/module.prop && echo "$p" > /m5/module.prop && ln -s /m4 /l4
for m in "" / // /m2 /m3 /l4 /l4/ /m5/ /m1; do ( MODPATH=$m; abort "! test" ) > /dev/null; echo "abort[$m] rc=$?"; done
for d in /m1 /m2 /m3 /m4 /m5 /etc /l4; do [ -e "$d" ] && echo "kept $d" || echo "gone $d"; done
SH
out=$(alt_drun abort --network none -v "$h:/w:ro" "$ALT_IMAGE" sh /w/abort.sh 2>&1)
want='abort[] rc=1
abort[/] rc=1
abort[//] rc=1
abort[/m2] rc=1
abort[/m3] rc=1
abort[/l4] rc=1
abort[/l4/] rc=1
abort[/m5/] rc=1
abort[/m1] rc=1
gone /m1
kept /m2
kept /m3
kept /m4
gone /m5
kept /etc
kept /l4'
if [ "$out" = "$want" ]; then
  ok "fallback abort removes only a real MODPATH with this module's module.prop"
else
  bad "fallback abort: $(echo "$out" | tr '\n' ' ')"
fi
rm -rf "$h"
[ "$FAILS" -eq 0 ]
