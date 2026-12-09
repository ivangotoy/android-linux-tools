# ndk/module/alt-list (real script) under busybox ash (alpine:3.22, no network) with a rename map and origins.txt as
# customize.sh and stage.py write them: the listing modes (none, -m, -r) are unchanged; -v prints installed name,
# version and linkage; NAME looks a tool up by its name or its installed name (exit 1 for one that is not
# installed); -h prints the help (exit 0); an unknown option prints it to stderr (exit 2).
. "$ALT_TESTS/lib.sh"
command -v docker >/dev/null || { echo "tests: missing host tool docker" >&2; exit 2; }
docker image inspect alpine:3.22 >/dev/null 2>&1 || { echo "tests: docker image alpine:3.22 missing" >&2; exit 2; }
h=$(alt_scratch) || exit 2
mkdir -p "$h/rt/etc" "$h/rt/share/android-linux-tools"
printf 'alt-list alt-list -\nip ip-ng /system/bin/ip\njq jq -\n' > "$h/rt/etc/alt-tools.map"
printf '# tool origin version linkage (written at build time; names before -ng renames)\nip ndk 7.3.0 dynamic\njq ndk 1.8.2 static\n' \
  > "$h/rt/share/android-linux-tools/origins.txt"
cp "$ALT_TREE/ndk/module/alt-list" "$h/alt-list"
cat > "$h/run.sh" <<'SH'
mkdir -p /system/etc && ln -s /rt /system/etc/android-linux-tools
for a in "" -m -r -v ip jq-x ip-ng "jq alt-list" "jq nope" -h -x; do
  echo "== [$a]"
  # shellcheck disable=SC2086
  sh /w/alt-list $a 2>&1; echo "rc=$?"
done
rm /system/etc/android-linux-tools
echo "== [missing map]"; sh /w/alt-list 2>&1; echo "rc=$?"
SH
out=$(alt_drun alt-list --network none -v "$h/rt:/rt:ro" -v "$h/alt-list:/w/alt-list:ro" -v "$h/run.sh:/run.sh:ro" \
  alpine:3.22 sh /run.sh 2>&1)
# sect ARGS: the output of one call (lines after "== [ARGS]" up to the next "== [")
sect() { printf '%s\n' "$out" | awk -v k="== [$1]" '$0 == k {p = 1; next} /^== \[/ {p = 0} p'; }
check() {
  if [ "$(sect "$1")" = "$2" ]; then ok "alt-list $3"; else bad "alt-list $3: $(sect "$1" | tr '\n' '|')"; fi
}
check "" 'alt-list
ip-ng (renamed from ip: device has /system/bin/ip)
jq
rc=0' "(no option): installed names, renames annotated"
check -m 'alt-list alt-list -
ip ip-ng /system/bin/ip
jq jq -
rc=0' "-m: the map"
check -r 'ip -> ip-ng (device has /system/bin/ip)
rc=0' "-r: renames only"
check -v 'alt-list - -
ip-ng 7.3.0 dynamic
jq 1.8.2 static
rc=0' "-v: installed name, version, linkage (- for alt-list itself)"
check ip 'ip-ng (renamed from ip: device has /system/bin/ip): version 7.3.0, dynamic
rc=0' "NAME: a renamed tool by its own name"
check ip-ng 'ip-ng (renamed from ip: device has /system/bin/ip): version 7.3.0, dynamic
rc=0' "NAME: a renamed tool by its installed name"
check "jq alt-list" 'jq: version 1.8.2, static
alt-list: version -, -
rc=0' "NAME...: several names"
check jq-x 'alt-list: jq-x: not installed by android-linux-tools
rc=1' "NAME: a name that is not installed exits 1"
check "jq nope" 'jq: version 1.8.2, static
alt-list: nope: not installed by android-linux-tools
rc=1' "NAME...: one name not installed exits 1 after printing the others"
case "$(sect -h)" in
  "usage: alt-list "*"-v "*"NAME..."*"rc=0") ok "alt-list -h: help on stdout, exit 0" ;;
  *) bad "alt-list -h: $(sect -h | tr '\n' '|')" ;;
esac
case "$(sect -x)" in
  "usage: alt-list "*"rc=2") ok "alt-list -x: usage, exit 2" ;;
  *) bad "alt-list -x: $(sect -x | tr '\n' '|')" ;;
esac
check "missing map" 'alt-list: /system/etc/android-linux-tools/etc/alt-tools.map missing (module not installed by a root manager?)
rc=1' "without the map: message, exit 1"
rm -rf "$h"
[ "$FAILS" -eq 0 ]
