# ndk/build.sh (real script, in bwrap) with small fake recipes and local source tarballs.
. "$ALT_TESTS/lib.sh"

# new_tree: scratch dir with the build scripts of ALT_TREE under src/ndk; prints its path
new_tree() {
  local h; h=$(alt_scratch) || exit 2
  mkdir -p "$h/src/ndk/lib" "$h/src/ndk/recipes" "$h/src/fx" "$h/work"
  cp "$ALT_TREE/ndk/build.sh" "$ALT_TREE/ndk/Dockerfile" "$ALT_TREE/ndk/build.conf" "$h/src/ndk/"
  cp "$ALT_TREE/ndk/lib/env.sh" "$ALT_TREE/ndk/lib/api-site.py" "$h/src/ndk/lib/"
  echo "$h"
}
# tarball H NAME [nolicence]: src/fx/NAME-1.tar.gz with hello.txt and (unless nolicence) a LICENSE; prints its sha256
tarball() {
  mkdir -p "$1/fx-src/$2-1"
  echo "$2" > "$1/fx-src/$2-1/hello.txt"
  [ "${3:-}" = nolicence ] || echo "MIT example" > "$1/fx-src/$2-1/LICENSE"
  tar -C "$1/fx-src" --sort=name --mtime=@0 --owner=0 --group=0 -czf "$1/src/fx/$2-1.tar.gz" "$2-1"
  sha256sum "$1/src/fx/$2-1.tar.gz" | cut -d' ' -f1
}
# recipe H NAME URL SHA BODY: write src/ndk/recipes/NAME.sh with build() { BODY; }
recipe() {
  printf 'VERSION=1\nURL=%s\nSHA256=%s\nLICENSE=MIT\nbuild() { %s; }\n' "$3" "$4" "$5" > "$1/src/ndk/recipes/$2.sh"
}
build() {
  local h=$1; shift
  alt_bwrap "$h/root" "$h/src" "$h/work" bash /src/ndk/build.sh "$@"
}

# a recipe input under ndk/module/<recipe>/ (git's gitconfig) is part of the recipe's identity
case_module_input() {
  local h sha; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altmod)
  recipe "$h" altmod file:///src/fx/altmod-1.tar.gz "$sha" \
    'mkdir -p "$OUT/data/rt/altmod/etc"; cp "$SRCROOT/ndk/module/altmod/conf" "$OUT/data/rt/altmod/etc/conf"'
  mkdir -p "$h/src/ndk/module/altmod"
  echo v1 > "$h/src/ndk/module/altmod/conf"
  build "$h" altmod > "$h/run1.txt" 2>&1 || { bad "module input: first build failed"; rm -rf "$h"; return; }
  echo v2 > "$h/src/ndk/module/altmod/conf"
  build "$h" altmod > "$h/run2.txt" 2>&1 || { bad "module input: second build failed"; rm -rf "$h"; return; }
  if [ "$(cat "$h/work/out/data/rt/altmod/etc/conf")" = v2 ]; then
    ok "module input: edited ndk/module/altmod/conf rebuilds the recipe"
  else
    bad "module input: edited ndk/module/altmod/conf, the cached build still has $(cat "$h/work/out/data/rt/altmod/etc/conf")"
  fi
  rm -rf "$h"
}

# a failed rebuild must not leave the previous stamp: build.sh has already removed the recipe's package
# (pkg/<recipe>) at that point, so reverting the recipe would otherwise reuse a stamp whose output is gone
case_failed_rebuild() {
  local h sha; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altlib)
  recipe "$h" altlib file:///src/fx/altlib-1.tar.gz "$sha" 'mkdir -p "$PKGDIR/lib"; echo lib > "$PKGDIR/lib/libalt.a"'
  cp "$h/src/ndk/recipes/altlib.sh" "$h/altlib.sh.good"
  build "$h" altlib > "$h/run1.txt" 2>&1 || { bad "failed rebuild: first build failed"; rm -rf "$h"; return; }
  echo 'build() { false; }' >> "$h/src/ndk/recipes/altlib.sh"
  if build "$h" altlib > "$h/run2.txt" 2>&1; then bad "failed rebuild: the broken recipe built"; rm -rf "$h"; return; fi
  cp "$h/altlib.sh.good" "$h/src/ndk/recipes/altlib.sh"
  build "$h" altlib > "$h/run3.txt" 2>&1 || { bad "failed rebuild: build after the revert failed"; rm -rf "$h"; return; }
  if [ -f "$h/work/build/pkg/altlib/lib/libalt.a" ]; then
    ok "failed rebuild: the reverted recipe is built again, its package is present"
  else
    bad "failed rebuild: reverted recipe reused its old stamp, pkg/altlib is missing ($(grep -c ' build altlib' "$h/run3.txt") build lines in run 3)"
  fi
  rm -rf "$h"
}

# a download whose connection the server resets once must be retried, not fail the recipe
case_fetch_reset() {
  local h sha port spid rc i; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altrst)
  cat > "$h/server.py" <<'PY'
import socket, struct, sys
# first connection: request read, then reset (RST); later ones get the tarball
data = open(sys.argv[1], 'rb').read()
s = socket.socket()
s.bind(('127.0.0.1', 0))
s.listen(8)
open(sys.argv[2], 'w').write(str(s.getsockname()[1]))
c, _ = s.accept()
c.recv(65536)
c.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack('ii', 1, 0))
c.close()
while True:
    c, _ = s.accept()
    c.recv(65536)
    c.sendall(b'HTTP/1.0 200 OK\r\nContent-Length: %d\r\n\r\n' % len(data) + data)
    c.close()
PY
  python3 -I "$h/server.py" "$h/src/fx/altrst-1.tar.gz" "$h/port" & spid=$!
  for i in $(seq 50); do [ -s "$h/port" ] && break; sleep 0.1; done
  port=$(cat "$h/port")
  [ -n "$port" ] || { bad "fetch reset: test server did not start"; kill "$spid" 2>/dev/null; rm -rf "$h"; return; }
  recipe "$h" altrst "http://127.0.0.1:$port/altrst-1.tar.gz" "$sha" 'cat hello.txt'
  ALT_TOOLS=$ALT_TOOLS timeout 120 bash -c "$(declare -f alt_bwrap build); build \"\$1\" altrst" _ "$h" > "$h/run.txt" 2>&1
  rc=$?
  kill "$spid" 2>/dev/null; wait "$spid" 2>/dev/null
  if [ "$rc" -eq 0 ] && ls "$h/work/build/stamps/altrst."* >/dev/null 2>&1; then
    ok "fetch reset: a download reset by the server is retried and fetches the source"
  else
    bad "fetch reset: rc=$rc $(grep -m2 -e 'curl:' -e 'FETCH FAILED' "$h/run.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# a download that stalls (connection open, no data) must time out and be retried, not hang the build
case_fetch_stall() {
  local h sha port spid rc i; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altnet)
  cat > "$h/server.py" <<'PY'
import socket, sys
# first connection: accepted and never answered; later ones get the tarball
data = open(sys.argv[1], 'rb').read()
s = socket.socket()
s.bind(('127.0.0.1', 0))
s.listen(8)
open(sys.argv[2], 'w').write(str(s.getsockname()[1]))
held = [s.accept()[0]]
while True:
    c, _ = s.accept()
    c.recv(65536)
    c.sendall(b'HTTP/1.0 200 OK\r\nContent-Length: %d\r\n\r\n' % len(data) + data)
    c.close()
PY
  python3 -I "$h/server.py" "$h/src/fx/altnet-1.tar.gz" "$h/port" & spid=$!
  for i in $(seq 50); do [ -s "$h/port" ] && break; sleep 0.1; done
  port=$(cat "$h/port")
  recipe "$h" altnet "http://127.0.0.1:$port/altnet-1.tar.gz" "$sha" 'cat hello.txt'
  ALT_TOOLS=$ALT_TOOLS timeout 150 bash -c "$(declare -f alt_bwrap build); build \"\$1\" altnet" _ "$h" > "$h/run.txt" 2>&1
  rc=$?
  kill "$spid" 2>/dev/null; wait "$spid" 2>/dev/null
  if [ "$rc" -eq 0 ] && ls "$h/work/build/stamps/altnet."* >/dev/null 2>&1; then
    ok "fetch stall: the stalled download timed out and the retry fetched the source"
  elif [ "$rc" -eq 124 ]; then
    bad "fetch stall: build.sh still waiting on the stalled download after 150 s"
  else
    bad "fetch stall: rc=$rc $(tail -n 3 "$h/run.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# SOURCE_DATE_EPOCH (ndk/build.conf) is exported into every build: a new value must rebuild the recipe
case_source_date_epoch() {
  local h sha; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altsde)
  recipe "$h" altsde file:///src/fx/altsde-1.tar.gz "$sha" \
    'mkdir -p "$OUT/data"; echo "$SOURCE_DATE_EPOCH" > "$OUT/data/altsde"'
  build "$h" altsde > "$h/run1.txt" 2>&1 || { bad "SOURCE_DATE_EPOCH: first build failed"; rm -rf "$h"; return; }
  sed -i 's/^SOURCE_DATE_EPOCH=.*/SOURCE_DATE_EPOCH=1700000000/' "$h/src/ndk/build.conf"
  build "$h" altsde > "$h/run2.txt" 2>&1 || { bad "SOURCE_DATE_EPOCH: second build failed"; rm -rf "$h"; return; }
  if [ "$(cat "$h/work/out/data/altsde")" = 1700000000 ]; then
    ok "SOURCE_DATE_EPOCH: a new value rebuilds the recipe"
  else
    bad "SOURCE_DATE_EPOCH: new value in build.conf, the cached build still has $(cat "$h/work/out/data/altsde")"
  fi
  rm -rf "$h"
}

# the real cacert recipe (offline: its downloads are placed in dl/ and the recipe's pins are set to them) must
# leave the MPL-2.0 text of the CA bundle in out/licenses/cacert/ for stage.py's licence rows
case_cacert_licence() {
  local h v; h=$(new_tree) || exit 2
  mkdir -p "$h/work/dl"
  v=$(sed -n 's/^VERSION=//p' "$ALT_TREE/ndk/recipes/cacert.sh")
  printf '## example CA bundle\n-----BEGIN CERTIFICATE-----\nAAAA\n-----END CERTIFICATE-----\n' > "$h/work/dl/cacert-$v.pem"
  printf 'Mozilla Public License Version 2.0\n==================================\n(example text)\n' > "$h/work/dl/MPL-2.0.txt"
  python3 -I - "$ALT_TREE/ndk/recipes/cacert.sh" "$h/src/ndk/recipes/cacert.sh" "$h/work/dl/cacert-$v.pem" "$h/work/dl/MPL-2.0.txt" <<'PY'
import hashlib, re, sys
src, dst, pem, mpl = sys.argv[1:5]
sha = lambda p: hashlib.sha256(open(p, 'rb').read()).hexdigest()
out = []
for line in open(src):
    if line.startswith('SHA256='):
        line = 'SHA256=%s\n' % sha(pem)
    elif 'MPL-2.0.txt' in line:
        line = re.sub(r'[0-9a-f]{64}', sha(mpl), line)
    out.append(line)
open(dst, 'w').write(''.join(out))
PY
  build "$h" cacert > "$h/run.txt" 2>&1 || { bad "cacert: build failed: $(tail -n 3 "$h/run.txt" | tr '\n' ' ')"; rm -rf "$h"; return; }
  if grep -l -s 'Mozilla Public License Version 2.0' "$h/work/out/licenses/cacert/"* > /dev/null; then
    ok "cacert: MPL-2.0 text in out/licenses/cacert ($(ls "$h/work/out/licenses/cacert" | tr '\n' ' '))"
  else
    bad "cacert: no MPL-2.0 text in out/licenses/cacert ($(ls "$h/work/out/licenses/cacert" 2>/dev/null | tr '\n' ' '))"
  fi
  rm -rf "$h"
}

# dl/ is shared by every recipe: two different files under one download name must stop the build before any
# fetch; the same name with the same sha256 (one file used by several recipes) stays allowed
case_dl_collision() {
  local h sa sb
  h=$(new_tree) || exit 2
  mkdir -p "$h/src/fx/a" "$h/src/fx/b" "$h/fx-src/x-1"
  echo "MIT example" > "$h/fx-src/x-1/LICENSE"
  echo a > "$h/fx-src/x-1/hello.txt"; tar -C "$h/fx-src" -czf "$h/src/fx/a/x-1.tar.gz" x-1
  echo b > "$h/fx-src/x-1/hello.txt"; tar -C "$h/fx-src" -czf "$h/src/fx/b/x-1.tar.gz" x-1
  sa=$(sha256sum "$h/src/fx/a/x-1.tar.gz" | cut -d' ' -f1); sb=$(sha256sum "$h/src/fx/b/x-1.tar.gz" | cut -d' ' -f1)
  recipe "$h" alta file:///src/fx/a/x-1.tar.gz "$sa" 'cat hello.txt'
  recipe "$h" altb file:///src/fx/b/x-1.tar.gz "$sb" 'cat hello.txt'
  printf 'SRCDIR=x-1\n' >> "$h/src/ndk/recipes/alta.sh"; printf 'SRCDIR=x-1\n' >> "$h/src/ndk/recipes/altb.sh"
  if build "$h" alta altb > "$h/run1.txt" 2>&1; then
    bad "dl collision: alta and altb (x-1.tar.gz, different sha256) both built"
  elif grep -q ' fetch ' "$h/run1.txt"; then
    bad "dl collision: build failed, but only after a fetch: $(grep -m1 ' fetch ' "$h/run1.txt")"
  elif grep -q 'x-1.tar.gz' "$h/run1.txt"; then
    ok "dl collision: different files under one download name stop the build before any fetch"
  else
    bad "dl collision: build failed without naming x-1.tar.gz: $(tail -n 2 "$h/run1.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h/work"/*
  recipe "$h" altb file:///src/fx/a/x-1.tar.gz "$sa" 'cat hello.txt'
  printf 'SRCDIR=x-1\n' >> "$h/src/ndk/recipes/altb.sh"
  if build "$h" alta altb > "$h/run2.txt" 2>&1; then
    ok "dl collision: one file shared by two recipes (same name, same sha256) builds"
  else
    bad "dl collision: same name and sha256 refused: $(tail -n 2 "$h/run2.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# a download is checked before it gets its name in dl/: a failed download leaves no .part, a file with the wrong
# sha256 (main source or EXTRA_SRCS) never appears under the download name, and the recipe fails
ZERO64=0000000000000000000000000000000000000000000000000000000000000000
case_fetch_verify() {
  local h sha port spid; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altpart)
  cat > "$h/short.py" <<'PY2'
import socket, sys
# every connection: headers for 1000 bytes, then 10 bytes and close (curl: partial file, exit 18)
s = socket.socket()
s.bind(('127.0.0.1', 0))
s.listen(8)
open(sys.argv[1], 'w').write(str(s.getsockname()[1]))
while True:
    c, _ = s.accept()
    c.recv(65536)
    c.sendall(b'HTTP/1.0 200 OK\r\nContent-Length: 1000\r\n\r\n' + b'0123456789')
    c.close()
PY2
  # the port arrives through a fifo: reading it blocks until the server is listening (no polling); bounded, so a
  # server that dies before opening the fifo fails the case instead of hanging it
  mkfifo "$h/port"
  python3 -I "$h/short.py" "$h/port" & spid=$!
  port=$(timeout 60 cat "$h/port")
  [ -n "$port" ] || { bad "fetch verify: test server did not start"; kill "$spid" 2>/dev/null; rm -rf "$h"; return; }
  recipe "$h" altpart "http://127.0.0.1:$port/altpart-1.tar.gz" "$sha" 'cat hello.txt'
  if build "$h" altpart > "$h/run1.txt" 2>&1; then
    bad "fetch verify: a failed download built"
  elif [ -e "$h/work/dl/altpart-1.tar.gz" ] || [ -e "$h/work/dl/altpart-1.tar.gz.part" ]; then
    bad "fetch verify: failed download left $(ls "$h/work/dl" | tr '\n' ' ')"
  else
    ok "fetch verify: a failed download leaves nothing in dl/"
  fi
  kill "$spid" 2>/dev/null; wait "$spid" 2>/dev/null
  recipe "$h" altbad file:///src/fx/altpart-1.tar.gz "$ZERO64" 'cat hello.txt'
  printf 'TARBALL=altbad-1.tar.gz\nSRCDIR=altpart-1\n' >> "$h/src/ndk/recipes/altbad.sh"
  if build "$h" altbad > "$h/run2.txt" 2>&1; then
    bad "fetch verify: a source with the wrong sha256 built"
  elif [ -e "$h/work/dl/altbad-1.tar.gz" ] || [ -e "$h/work/dl/altbad-1.tar.gz.part" ]; then
    bad "fetch verify: wrong sha256 left $(ls "$h/work/dl" | tr '\n' ' ')"
  else
    ok "fetch verify: a source with the wrong sha256 never gets its name in dl/"
  fi
  echo extra > "$h/src/fx/extra.txt"
  recipe "$h" altextra file:///src/fx/altpart-1.tar.gz "$sha" 'cat hello.txt'
  printf 'TARBALL=altextra-1.tar.gz\nSRCDIR=altpart-1\nEXTRA_SRCS=("file:///src/fx/extra.txt %s")\n' "$ZERO64" >> "$h/src/ndk/recipes/altextra.sh"
  if build "$h" altextra > "$h/run3.txt" 2>&1; then
    bad "fetch verify: an EXTRA_SRCS file with the wrong sha256 built"
  elif [ -e "$h/work/dl/extra.txt" ] || [ -e "$h/work/dl/extra.txt.part" ]; then
    bad "fetch verify: EXTRA_SRCS wrong sha256 left $(ls "$h/work/dl" | tr '\n' ' ')"
  else
    ok "fetch verify: an EXTRA_SRCS file with the wrong sha256 never gets its name in dl/"
  fi
  rm -rf "$h"
}

# a source already in dl/ with the right sha256 is used without any download (URL unreachable); a cached file
# with the wrong sha256 is not used: the recipe downloads again and fails when that download fails
case_fetch_cached() {
  local h sha; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altcache)
  mkdir -p "$h/work/dl"
  cp "$h/src/fx/altcache-1.tar.gz" "$h/work/dl/"
  recipe "$h" altcache file:///src/fx/missing/altcache-1.tar.gz "$sha" 'cat hello.txt'
  if build "$h" altcache > "$h/run1.txt" 2>&1 && ! grep -q ' fetch ' "$h/run1.txt"; then
    ok "fetch cached: a verified file in dl/ is used without a download"
  else
    bad "fetch cached: $(tail -n 3 "$h/run1.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h/work/build/stamps"
  echo corrupt > "$h/work/dl/altcache-1.tar.gz"
  if build "$h" altcache > "$h/run2.txt" 2>&1; then
    bad "fetch cached: a corrupt cached file built"
  elif [ "$(cat "$h/work/dl/altcache-1.tar.gz")" = corrupt ] && [ ! -e "$h/work/dl/altcache-1.tar.gz.part" ] && grep -q ' fetch ' "$h/run2.txt"; then
    ok "fetch cached: a corrupt cached file is not used, the failed re-download fails the recipe"
  else
    bad "fetch cached: corrupt cached file: $(tail -n 3 "$h/run2.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# recipe values reach the meta record byte for byte: quotes, a backslash, $(...) and a line break in
# CHECKSUM_SOURCE and LICENSE are data, never code
case_meta_values() {
  local h sha; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altmeta)
  recipe "$h" altmeta file:///src/fx/altmeta-1.tar.gz "$sha" 'cat hello.txt'
  cat >> "$h/src/ndk/recipes/altmeta.sh" <<'R'
CHECKSUM_SOURCE='key "A" \d $(touch /work/pwned) """ x'"'"'y
second line'
LICENSE='MIT AND "X" \ $(id)'
R
  build "$h" altmeta > "$h/run.txt" 2>&1 || { bad "meta values: build failed: $(tail -n 3 "$h/run.txt" | tr '\n' ' ')"; rm -rf "$h"; return; }
  if python3 -I - "$h/work/out/meta/altmeta.json" <<'PY2'
import json, sys
m = json.load(open(sys.argv[1]))
assert m['checksum_source'] == 'key "A" \\d $(touch /work/pwned) """ x\'y\nsecond line', repr(m['checksum_source'])
assert m['license'] == 'MIT AND "X" \\ $(id)', repr(m['license'])
assert m['recipe'] == 'altmeta' and m['version'] == '1' and m['linkage'] == 'static', m
PY2
  then
    if [ -e "$h/work/pwned" ]; then bad "meta values: \$(...) in a recipe value was executed"; else ok "meta values: quotes, backslash, \$(...) and a line break arrive unchanged in the meta JSON"; fi
  else
    bad "meta values: meta JSON differs from the recipe values"
  fi
  rm -rf "$h"
}

# install_link (ndk/lib/env.sh): the other name of a multi-call program lands in the recipe's meta bins and links
# ("NAME TARGET" pairs stage.py turns into etc/alt-links), and a copy an earlier build left in /work/out/bin under
# that name is removed; a rebuild after the recipe dropped install_link records no links; a link to a program the
# recipe did not install stops the build
case_install_link() {
  local h sha; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altln)
  # shellcheck disable=SC2016
  recipe "$h" altln file:///src/fx/altln-1.tar.gz "$sha" \
    'cp hello.txt "$OUT/bin/altln"; echo altln >> "$B/meta/$NAME.bins"; install_link altln altln-two; install_link altln altln-three'
  mkdir -p "$h/work/out/bin" && echo old > "$h/work/out/bin/altln-two"
  build "$h" altln > "$h/run.txt" 2>&1 || { bad "install_link: build failed: $(tail -n 3 "$h/run.txt" | tr '\n' ' ')"; rm -rf "$h"; return; }
  if python3 -I - "$h/work/out/meta/altln.json" <<'PY2' && [ ! -e "$h/work/out/bin/altln-two" ]
import json, sys
m = json.load(open(sys.argv[1]))
assert m['bins'] == ['altln', 'altln-three', 'altln-two'], m['bins']
assert m['links'] == {'altln-three': 'altln', 'altln-two': 'altln'}, m['links']
PY2
  then
    ok "install_link: names in the meta bins and links, the old copy in /work/out/bin removed"
  else
    bad "install_link: meta $(cat "$h/work/out/meta/altln.json" | tr -d '\n '), out/bin: $(find "$h/work/out/bin" -type f -printf '%f ')"
  fi
  # shellcheck disable=SC2016
  recipe "$h" altln file:///src/fx/altln-1.tar.gz "$sha" 'cp hello.txt "$OUT/bin/altln"; echo altln >> "$B/meta/$NAME.bins"'
  if ! build "$h" altln > "$h/run1.txt" 2>&1; then
    bad "install_link: rebuild without install_link failed: $(tail -n 3 "$h/run1.txt" | tr '\n' ' ')"
  elif python3 -I - "$h/work/out/meta/altln.json" <<'PY2'
import json, sys
m = json.load(open(sys.argv[1]))
assert m['bins'] == ['altln'] and m['links'] == {}, m
PY2
  then
    ok "install_link: a rebuild whose recipe dropped install_link records no links"
  else
    bad "install_link: links of the earlier build kept: $(tr -d '\n ' < "$h/work/out/meta/altln.json")"
  fi
  recipe "$h" altln file:///src/fx/altln-1.tar.gz "$sha" 'install_link nothere altln-two'
  if build "$h" altln > "$h/run2.txt" 2>&1; then
    bad "install_link: a link to a program the recipe did not install built"
  elif grep -q 'install_link: nothere is not installed by altln' "$h/work/build/logs/altln.log"; then
    ok "install_link: a link to a program the recipe did not install stops the build"
  else
    bad "install_link: failed without the reason: $(tail -n 3 "$h/work/build/logs/altln.log" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# every package ships a licence text: a source without COPYING*/LICENSE*/... and no LICENSE.* from the recipe stops
# the build, naming the recipe; a recipe that adds its own LICENSE.* file builds
case_licence_required() {
  local h sha; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altnolic nolicence)
  recipe "$h" altnolic file:///src/fx/altnolic-1.tar.gz "$sha" 'cat hello.txt'
  if build "$h" altnolic > "$h/run1.txt" 2>&1; then
    bad "licence required: a source without any licence file built"
  elif grep -q 'NO LICENCE FILE altnolic' "$h/run1.txt" && [ -z "$(find "$h/work/build/stamps" -name 'altnolic.*')" ]; then
    ok "licence required: a source without a licence file stops the build, naming the recipe, no stamp"
  else
    bad "licence required: failed without the message or with a stamp: $(tail -n 2 "$h/run1.txt" | tr '\n' ' ')"
  fi
  # the message names every name pattern build.sh looks for (its ls -d list)
  local pats p miss=; read -ra pats <<< "$(sed -n 's/.*ls -d \(COPYING[^)]*\) 2>\/dev\/null).*/\1/p' "$ALT_TREE/ndk/build.sh")"
  for p in "${pats[@]}"; do grep 'NO LICENCE FILE altnolic' "$h/run1.txt" | grep -qF " $p" || miss="$miss $p"; done
  if [ "${#pats[@]}" -gt 0 ] && [ -z "$miss" ]; then
    ok "licence required: the message names every licence file pattern of build.sh (${#pats[@]})"
  else
    bad "licence required: message lacks:${miss:- (no pattern list found in build.sh)}"
  fi
  recipe "$h" altnolic file:///src/fx/altnolic-1.tar.gz "$sha" 'echo "MIT example" > LICENSE.altnolic'
  if build "$h" altnolic > "$h/run2.txt" 2>&1 && [ -f "$h/work/out/licenses/altnolic/LICENSE.altnolic" ]; then
    ok "licence required: a licence file the recipe adds is enough"
  else
    bad "licence required: recipe-added LICENSE.altnolic refused: $(tail -n 2 "$h/run2.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# the patches in ndk/patches/<recipe>/: applied in order before build(), listed in the meta record and shipped next
# to the licence; an edited patch rebuilds the recipe; a patch that does not apply stops the build without a stamp
case_patches() {
  local h sha p; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altpat)
  recipe "$h" altpat file:///src/fx/altpat-1.tar.gz "$sha" 'mkdir -p "$PKGDIR"; cp hello.txt "$PKGDIR/hello.txt"'
  mkdir -p "$h/src/ndk/patches/altpat"
  p="$h/src/ndk/patches/altpat/0001-hello.patch"
  printf '%s\n' 'Subject: example' '' '--- a/hello.txt' '+++ b/hello.txt' '@@ -1 +1 @@' '-altpat' '+patched one' > "$p"
  build "$h" altpat > "$h/run1.txt" 2>&1 || { bad "patches: first build failed: $(tail -n 2 "$h/run1.txt" | tr '\n' ' ')"; rm -rf "$h"; return; }
  if [ "$(cat "$h/work/build/pkg/altpat/hello.txt")" != "patched one" ] || ! cmp -s "$p" "$h/work/out/licenses/altpat/0001-hello.patch" ||
     ! python3 -I -c 'import json,sys;sys.exit(json.load(open(sys.argv[1]))["patches"] != ["0001-hello.patch"])' "$h/work/out/meta/altpat.json"; then
    bad "patches: not applied, not shipped next to the licence or not in the meta record"
    rm -rf "$h"; return
  fi
  sed -i 's/^+patched one$/+patched two/' "$p"
  build "$h" altpat > "$h/run2.txt" 2>&1 || { bad "patches: build after the patch edit failed"; rm -rf "$h"; return; }
  if [ "$(cat "$h/work/build/pkg/altpat/hello.txt")" != "patched two" ]; then
    bad "patches: an edited patch did not rebuild the recipe"
    rm -rf "$h"; return
  fi
  sed -i 's/^-altpat$/-no such line/' "$p"
  if build "$h" altpat > "$h/run3.txt" 2>&1; then
    bad "patches: a patch that does not apply built"
  elif grep -q 'PATCH FAILED altpat 0001-hello.patch' "$h/run3.txt" && [ -z "$(find "$h/work/build/stamps" -name 'altpat.*')" ]; then
    ok "patches: applied, listed and shipped; an edit rebuilds; a patch that does not apply stops the build, no stamp"
  else
    bad "patches: a failed patch without the message or with a stamp: $(tail -n 2 "$h/run3.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# a renamed patch (same content) rebuilds the recipe: the licence directory and the meta record (MANIFEST.json and
# NOTICE rows) name the patch file that is applied now, not the old name
case_patch_rename() {
  local h sha d; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altpren)
  recipe "$h" altpren file:///src/fx/altpren-1.tar.gz "$sha" 'cat hello.txt'
  d="$h/src/ndk/patches/altpren"
  mkdir -p "$d"
  printf '%s\n' 'Subject: example' '' '--- a/hello.txt' '+++ b/hello.txt' '@@ -1 +1 @@' '-altpren' '+patched' > "$d/0001-hello.patch"
  build "$h" altpren > "$h/run1.txt" 2>&1 || { bad "patch rename: first build failed"; rm -rf "$h"; return; }
  mv "$d/0001-hello.patch" "$d/0001-hello-renamed.patch"
  build "$h" altpren > "$h/run2.txt" 2>&1 || { bad "patch rename: build after the rename failed"; rm -rf "$h"; return; }
  if [ "$(ls "$h/work/out/licenses/altpren" | tr '\n' ' ')" = "0001-hello-renamed.patch LICENSE " ] &&
     python3 -I -c 'import json,sys;sys.exit(json.load(open(sys.argv[1]))["patches"] != ["0001-hello-renamed.patch"])' "$h/work/out/meta/altpren.json"; then
    ok "patch rename: a renamed patch rebuilds the recipe, the licence directory and the meta record name the new file"
  else
    bad "patch rename: after the rename: licences $(ls "$h/work/out/licenses/altpren" | tr '\n' ' '), meta $(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["patches"])' "$h/work/out/meta/altpren.json")"
  fi
  rm -rf "$h"
}

# the patches ship next to the licence: when copying them there fails, the recipe fails without a stamp
case_patch_copy() {
  local h sha; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altpcp)
  recipe "$h" altpcp file:///src/fx/altpcp-1.tar.gz "$sha" 'cat hello.txt'
  mkdir -p "$h/src/ndk/patches/altpcp" "$h/root/alt-path"
  printf '%s\n' 'Subject: example' '' '--- a/hello.txt' '+++ b/hello.txt' '@@ -1 +1 @@' '-altpcp' '+patched' \
    > "$h/src/ndk/patches/altpcp/0001-hello.patch"
  # cp that fails for a copy of a patch into licenses/ and is the host's cp otherwise
  cat > "$h/root/alt-path/cp" <<'SH'
#!/bin/sh
for a in "$@"; do last=$a; done
for a in "$@"; do
  case "$a:$last" in *.patch:*/licenses/*) echo "cp: cannot copy $a (test)" >&2; exit 1 ;; esac
done
exec /usr/bin/cp "$@"
SH
  chmod 755 "$h/root/alt-path/cp"
  if ALT_TOOLS=${ALT_TOOLS/ cp / } build "$h" altpcp > "$h/run.txt" 2>&1; then
    bad "patch copy: the recipe built although its patch was not copied next to the licence"
  elif grep -q 'cp: cannot copy .*0001-hello.patch (test)' "$h/run.txt" && [ -z "$(find "$h/work/build/stamps" -name 'altpcp.*')" ]; then
    ok "patch copy: a failed copy of a patch next to the licence stops the recipe, no stamp"
  else
    bad "patch copy: $(tail -n 3 "$h/run.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# a rebuild starts without the recipe's old runtime data (stage.py packs all of out/data/rt/<recipe>): a file the
# new build no longer writes is gone
case_rt_data() {
  local h sha; h=$(new_tree) || exit 2
  sha=$(tarball "$h" altrt)
  recipe "$h" altrt file:///src/fx/altrt-1.tar.gz "$sha" \
    'mkdir -p "$OUT/data/rt/altrt/share"; echo a > "$OUT/data/rt/altrt/share/a"; echo b > "$OUT/data/rt/altrt/share/b"'
  build "$h" altrt > "$h/run1.txt" 2>&1 || { bad "rt data: first build failed"; rm -rf "$h"; return; }
  recipe "$h" altrt file:///src/fx/altrt-1.tar.gz "$sha" 'mkdir -p "$OUT/data/rt/altrt/share"; echo a2 > "$OUT/data/rt/altrt/share/a"'
  build "$h" altrt > "$h/run2.txt" 2>&1 || { bad "rt data: second build failed"; rm -rf "$h"; return; }
  if [ "$(cd "$h/work/out/data/rt/altrt" && find . -type f | sort | tr '\n' ' ')" = "./share/a " ] &&
     [ "$(cat "$h/work/out/data/rt/altrt/share/a")" = a2 ]; then
    ok "rt data: a rebuilt recipe's runtime data has only the files the new build writes"
  else
    bad "rt data: after the rebuild: $(cd "$h/work/out/data/rt/altrt" && find . -type f | sort | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# the full build (no arguments, every recipe of recipes.list): a failed recipe is built once, the recipes that
# depend on it (altdx directly, altdy through altdx) are listed as failed without a build, nothing is packaged;
# once it builds, everything is packaged
case_full_build() {
  local h r sha f; h=$(new_tree) || exit 2
  for r in altdf altdx altdy altdok; do
    sha=$(tarball "$h" "$r")
    recipe "$h" "$r" "file:///src/fx/$r-1.tar.gz" "$sha" 'cat hello.txt'
  done
  echo 'build() { false; }' >> "$h/src/ndk/recipes/altdf.sh"
  echo 'DEPS=altdf' >> "$h/src/ndk/recipes/altdx.sh"
  echo 'DEPS=altdx' >> "$h/src/ndk/recipes/altdy.sh"
  printf '%s\n' '# test list' 'altdx altdy' altdf altdok > "$h/src/ndk/recipes.list"
  printf '%s\n' 'touch /work/out/packaged' > "$h/src/ndk/package.sh"
  if build "$h" > "$h/run1.txt" 2>&1; then
    bad "full build: a failed recipe still gave exit 0"
  else
    f=$(sort "$h/work/out/failed.txt" 2>/dev/null | tr '\n' ' ')
    if [ "$(grep -c ' build altdf ' "$h/run1.txt")" = 1 ] && [ "$f" = "altdf altdx altdy " ] &&
       grep -q 'SKIPPED altdx: dependency altdf failed' "$h/run1.txt" && grep -q 'SKIPPED altdy: dependency altdx failed' "$h/run1.txt" &&
       [ ! -e "$h/work/out/packaged" ] && ls "$h/work/build/stamps/altdok."* >/dev/null 2>&1; then
      ok "full build: a failed dependency is built once, its direct and indirect dependants are listed as failed, nothing is packaged"
    else
      bad "full build: $(grep -c ' build altdf ' "$h/run1.txt") builds of altdf, failed.txt: $f"
    fi
  fi
  sed -i '$d' "$h/src/ndk/recipes/altdf.sh"
  if build "$h" > "$h/run2.txt" 2>&1 && [ -z "$(tr -d '\n' < "$h/work/out/failed.txt")" ] && [ -e "$h/work/out/packaged" ] &&
     [ "$(find "$h/work/build/stamps" -type f -printf '%f\n' | cut -d. -f1 | sort | tr '\n' ' ')" = "altdf altdok altdx altdy " ]; then
    ok "full build: once the dependency builds, every recipe is built and the module is packaged"
  else
    bad "full build after the fix: $(tail -n 3 "$h/run2.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

case_module_input
case_patches
case_patch_rename
case_patch_copy
case_rt_data
case_full_build
case_licence_required
case_failed_rebuild
case_source_date_epoch
case_fetch_stall
case_fetch_reset
case_cacert_licence
case_dl_collision
case_fetch_verify
case_fetch_cached
case_meta_values
case_install_link
[ "$FAILS" -eq 0 ]
