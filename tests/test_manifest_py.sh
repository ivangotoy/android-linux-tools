# shellcheck shell=bash disable=SC1091
# ndk/scripts/manifest.py (real script, in bwrap) on a small staged module and ZIP: it writes the ZIP's .sha256
# (`sha256sum -c` passes in dist/) and dist/MANIFEST-v2.json with the ZIP's name, sha256 and size, the unpacked size
# of the staged tree (regular files only, symlinks not counted), the host-check error count and summary of
# host_checks.json, the tools of stage.json, and the NDK release and API level of the environment.
. "$ALT_TESTS/lib.sh"
h=$(alt_scratch) || exit 2
st=$h/work/stage/module/android-linux-tools
mkdir -p "$st/system/bin" "$h/work/dist"
printf 'abc\n' > "$st/module.prop"
head -c 1048576 /dev/zero > "$st/system/bin/big"
ln -s big "$st/system/bin/link"
cat > "$h/work/stage/stage.json" <<'J'
{"version": "v0.0-r1", "versionCode": 1, "stage": "/work/stage/module/android-linux-tools",
 "tools": [{"tool": "jq", "libexec": "jq"}]}
J
cat > "$h/work/stage/host_checks.json" <<'J'
{"errors": ["one", "two"], "summary": {"errors": 2, "wrappers": 1}}
J
printf 'not really a zip, only bytes to hash\n' > "$h/work/dist/android-linux-tools-v0.0-r1.zip"
out=$(alt_bwrap "$h/root" "$ALT_TREE" "$h/work" --setenv NDK_RELEASE r30 --setenv API 35 \
  python3 -I /src/ndk/scripts/manifest.py 2>&1); rc=$?
zsha=$(sha256sum "$h/work/dist/android-linux-tools-v0.0-r1.zip" | cut -d' ' -f1)
if [ "$rc" = 0 ] && [ "$out" = "android-linux-tools-v0.0-r1.zip $zsha 1.0 MB" ]; then
  ok "manifest.py: exit 0, prints ZIP name, sha256 and unpacked size"
else
  bad "manifest.py: rc=$rc output '$out'"
fi
if [ "$(cat "$h/work/dist/android-linux-tools-v0.0-r1.zip.sha256" 2>/dev/null)" = "$zsha  android-linux-tools-v0.0-r1.zip" ] &&
   (cd "$h/work/dist" && sha256sum -c --quiet android-linux-tools-v0.0-r1.zip.sha256); then
  ok "manifest.py: the .sha256 file verifies the ZIP with sha256sum -c"
else
  bad "manifest.py .sha256: $(cat "$h/work/dist/android-linux-tools-v0.0-r1.zip.sha256" 2>&1)"
fi
if python3 -I - "$h/work/dist/MANIFEST-v2.json" "$zsha" "$(stat -c %s "$h/work/dist/android-linux-tools-v0.0-r1.zip")" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
want = {'module': 'android-linux-tools', 'version': 'v0.0-r1', 'versionCode': 1, 'arch': 'aarch64', 'ndk': 'r30',
        'api': 35, 'zip': 'android-linux-tools-v0.0-r1.zip', 'zip_sha256': sys.argv[2], 'zip_bytes': int(sys.argv[3]),
        'unpacked_bytes': 1048576 + 4, 'unpacked_mb': 1.0, 'host_check_errors': 2,
        'host_check_summary': {'errors': 2, 'wrappers': 1}, 'tools': [{'tool': 'jq', 'libexec': 'jq'}]}
diff = {k: (m.get(k), v) for k, v in want.items() if m.get(k) != v}
extra = sorted(set(m) - set(want))
assert not diff and not extra, (diff, extra)
PY
then
  ok "manifest.py: MANIFEST-v2.json fields (sha256, sizes without the symlink, host-check errors, tools, NDK, API)"
else
  bad "manifest.py: MANIFEST-v2.json differs (see above)"
fi
rm -rf "$h"
[ "$FAILS" -eq 0 ]
