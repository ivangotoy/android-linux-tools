# android-linux-tools v2 installer hook (Magisk, KernelSU, APatch), for builds without Alpine/musl binaries.
# Uses only ui_print/abort/set_perm/set_perm_recursive from the manager, with fallbacks.

command -v ui_print >/dev/null 2>&1 || ui_print() { echo "$1"; }
# the managers' abort prints the message, removes $MODPATH and exits 1; the fallback does the same, but removes
# MODPATH only if it is a real directory (not /, not a symlink) holding this module's module.prop
if ! command -v abort >/dev/null 2>&1; then
  abort() {
    ui_print "$1"
    alt_m=$MODPATH
    while [ "${alt_m%/}" != "$alt_m" ]; do alt_m=${alt_m%/}; done
    if [ -n "$alt_m" ] && [ -d "$alt_m" ] && [ ! -L "$alt_m" ] && grep -qx 'id=android-linux-tools' "$alt_m/module.prop" 2>/dev/null; then
      rm -rf "$alt_m"
    fi
    exit 1
  }
fi
if ! command -v set_perm >/dev/null 2>&1; then
  set_perm() {
    chown "$2:$3" "$1" 2>/dev/null
    chmod "$4" "$1"
    chcon "${5:-u:object_r:system_file:s0}" "$1" 2>/dev/null
    return 0
  }
fi
if ! command -v set_perm_recursive >/dev/null 2>&1; then
  set_perm_recursive() {
    find "$1" -type d 2>/dev/null | while read -r alt_f; do set_perm "$alt_f" "$2" "$3" "$4" "$6"; done
    find "$1" -type f 2>/dev/null | while read -r alt_f; do set_perm "$alt_f" "$2" "$3" "$5" "$6"; done
  }
fi
[ -n "$MODPATH" ] || { ui_print "! MODPATH not set by the root manager"; exit 1; }

# one ZIP since the lite/full flavours were merged; it installs over either of them (same module id)
alt_version=$(sed -n 's/^version=//p' "$MODPATH/module.prop" 2>/dev/null)
ui_print "- Android Linux tools $alt_version"

# the root managers set ARCH and API for customize.sh; a check is skipped when its variable is not set. Every program
# is an aarch64 build for API level alt_min_api (ndk/lib/env.sh API, written here by ndk/scripts/stage.py).
alt_min_api=@API@
if [ -n "$ARCH" ] && [ "$ARCH" != arm64 ]; then
  abort "! device architecture $ARCH: this module needs arm64 (aarch64); not installing"
fi
if [ -n "$API" ]; then
  case $API in *[!0-9]*) false ;; *) [ "$API" -ge "$alt_min_api" ] ;; esac ||
    abort "! Android API level $API: this module needs API level $alt_min_api or newer; not installing"
fi

ALT_DIRS="/system/bin /system/xbin /system_ext/bin /product/bin /vendor/bin /vendor/xbin /odm/bin"
for alt_d in /apex/*/bin; do
  [ -d "$alt_d" ] && ALT_DIRS="$ALT_DIRS $alt_d"
done

# wrappers of this module: v2.2+ (ALTDIR=/system/etc/...) and older versions (MODDIR=...)
alt_is_module_file() {
  head -c 400 "$1" 2>/dev/null | grep -qE 'ALTDIR=/system/etc/android-linux-tools|MODDIR=/data/adb/modules/android-linux-tools'
}

alt_device_path() {
  for alt_dd in $ALT_DIRS; do
    if [ -e "$alt_dd/$1" ] || [ -L "$alt_dd/$1" ]; then
      alt_is_module_file "$alt_dd/$1" && continue
      echo "$alt_dd/$1"
      return 0
    fi
  done
  return 1
}

ALT_BIN="$MODPATH/system/bin"
# runtime files (programs, terminfo, CA bundle, scripts, data): module system/etc/android-linux-tools, mounted by
# the root manager at /system/etc/android-linux-tools so every uid can use them (/data/adb is 0700 root)
ALT_RT="$MODPATH/system/etc/android-linux-tools"
ALT_MAP="$ALT_RT/etc/alt-tools.map"
# printf, not ":": a failed redirection of a special builtin ends the shell without abort (no message, no cleanup)
alt_err=$( { mkdir -p "$ALT_RT/etc" && printf '' > "$ALT_MAP.new"; } 2>&1) ||
  abort "! cannot write $ALT_MAP.new: $alt_err; not installing"
alt_renamed=0
for alt_w in $(ls "$ALT_BIN" | sort); do
  alt_new=$alt_w
  alt_dev=$(alt_device_path "$alt_w")
  if [ -n "$alt_dev" ]; then
    alt_new="$alt_w-ng"
    while alt_device_path "$alt_new" >/dev/null || [ -e "$ALT_BIN/$alt_new" ]; do
      alt_new="$alt_new-ng"
    done
    # a wrapper that keeps the device's name would shadow the device binary: stop the install instead, with mv's
    # own error in the message (the installer's stderr may not be shown)
    alt_err=$(mv "$ALT_BIN/$alt_w" "$ALT_BIN/$alt_new" 2>&1) ||
      abort "! cannot rename $alt_w to $alt_new (device has $alt_dev): $alt_err; not installing"
    ui_print "  renamed $alt_w -> $alt_new (device has $alt_dev)"
    alt_renamed=$((alt_renamed + 1))
  fi
  # alt-list reads the map: an install whose map does not name its renames must stop, like a failed rename
  echo "$alt_w $alt_new ${alt_dev:--}" >> "$ALT_MAP.new" || abort "! cannot write $ALT_MAP.new; not installing"
done
alt_err=$(mv -f "$ALT_MAP.new" "$ALT_MAP" 2>&1) || abort "! cannot write $ALT_MAP: $alt_err; not installing"
ui_print "- $alt_renamed wrapper(s) renamed to avoid shadowing device binaries; run alt-list to see all"

# multi-call programs ship once: their other names (the program picks its mode from argv[0]) become hardlinks of
# it in libexec, listed as "NAME TARGET" in etc/alt-links; before set_perm_recursive, so they get its mode and
# label. A name that cannot be made stops the install with ln's own error (its wrapper would fail).
ALT_LINKS="$ALT_RT/etc/alt-links"
if [ -e "$ALT_LINKS" ]; then
  [ -f "$ALT_LINKS" ] && [ -r "$ALT_LINKS" ] || abort "! cannot read $ALT_LINKS; not installing"
  alt_linked=0
  while read -r alt_n alt_t; do
    [ -n "$alt_n" ] || continue
    alt_err=$(ln -f "$ALT_RT/libexec/$alt_t" "$ALT_RT/libexec/$alt_n" 2>&1) ||
      abort "! cannot link libexec/$alt_n to libexec/$alt_t: $alt_err; not installing"
    alt_linked=$((alt_linked + 1))
  done < "$ALT_LINKS"
  ui_print "- $alt_linked program name(s) linked in libexec"
fi

# root:root, system_file label; dirs, programs and scripts 0755, data 0644
ALT_CTX=u:object_r:system_file:s0
set_perm_recursive "$MODPATH" 0 0 0755 0644 "$ALT_CTX"
set_perm_recursive "$ALT_BIN" 0 0 0755 0755 "$ALT_CTX"
set_perm_recursive "$ALT_RT/libexec" 0 0 0755 0755 "$ALT_CTX"
for alt_s in dns-servers phone-test.sh; do
  [ -f "$ALT_RT/share/android-linux-tools/$alt_s" ] && set_perm "$ALT_RT/share/android-linux-tools/$alt_s" 0 0 0755 "$ALT_CTX"
done
# v2.1+: every program is an NDK (bionic) build (static, or linked against the system libc only): there is no
# bundled musl loader and no resolv.conf overlay; names resolve through Android netd, and DNS query tools
# take the active network's DNS servers from /system/etc/android-linux-tools/share/android-linux-tools/dns-servers.
ui_print "- Done. Reboot to activate."
