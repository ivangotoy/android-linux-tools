# ci/module-release.sh (real script) in a throwaway fixture repo: a stub ./build-ndk.sh makes the module files,
# a stub git answers ls-remote/push (everything else is the real git on the fixture), a stub curl plays the forge
# (FORGE_MODE picks the failure) and GitHub (GH_MODE). Both stubs record in $STATE/childenv when a token reaches
# their environment. No network.
. "$ALT_TESTS/lib.sh"
REAL_GIT=$(command -v git)
tok="t-$$-example"
ghtok="g-$$-example"
TAG=v9.9-r1

# new_fixture: scratch dir with repo/ (fixture git repo with the script under test), bin/ (stubs), state/; prints it
new_fixture() {
  local h cl="- $TAG: test change."; h=$(alt_scratch) || exit 2
  mkdir -p "$h/repo/ndk" "$h/repo/ci" "$h/bin" "$h/state" "$h/tmp" "$h/cache"
  cp "$ALT_TREE/ci/module-release.sh" "$h/repo/ci/"
  [ ! -f "$ALT_TREE/ci/github-copy.sh" ] || cp "$ALT_TREE/ci/github-copy.sh" "$h/repo/ci/"
  printf 'V2_VERSION=9.9\nMODULE_RELEASE=1\n' > "$h/repo/ndk/build.conf"
  cat > "$h/repo/README.md" <<'EOF'
# fixture
12 commands plus `alt-list`
## Contents (v1.0-r1)
From `dist/MANIFEST-v2.json` of the v1.0-r1 build.
| `android-linux-tools-v1.0-r1.zip` | 1 | 1.0 MB |
| Command | Recipe | Version | Linkage | libexec (KB) | Licence (SPDX) |
|---|---|---|---|---|---|
| `alttool` | altrecipe | 1.0 | static | 1 | MIT |
| `altip-ng` | altrecipe | 1.0 | dynamic | 9 (=altip) | MIT |
| `altlink` | altrecipe | 1.0 | static | 1 | MIT |
| `alt-list` | (module script) | | | | MIT |
## History
- v9.9-r1: test change.
EOF
  # FIX_HIST: the History bullet of README.md (default: this release's bullet)
  if [ -n "${FIX_HIST:-}" ]; then sed -i "s/^- v9\.9-r1: test change\.$/$FIX_HIST/" "$h/repo/README.md"; fi
  # FIX_CL: the bullets of CHANGELOG.md (default: this release's bullet)
  printf '# Changelog\n\nNewest release first.\n\n%s\n' "${FIX_CL-$cl}" > "$h/repo/CHANGELOG.md"
  cat > "$h/repo/build-ndk.sh" <<'EOF'
#!/usr/bin/env bash
set -eu
mkdir -p dist
python3 -I - <<'PY'
import json, os, zipfile
tag, url = "v9.9-r1", "https://forge.example.invalid/o/r"
z = f"dist/android-linux-tools-{tag}.zip"
with zipfile.ZipFile(z, "w") as f:
    f.writestr("module.prop", f"id=android-linux-tools\nversion={tag}\nversionCode=909001\n"
               f"updateJson={url}/raw/branch/main/update.json\n")
    # the packed programs (README size cells: 3000 bytes = 2 KB, 5000 bytes = 4 KB); ALT_EXTRA_TOOL: a command of the
    # MANIFEST without a README row
    f.writestr("system/etc/android-linux-tools/libexec/alttool", b"\0" * 3000)
    f.writestr("system/etc/android-linux-tools/libexec/altip", b"\0" * 5000)
tools = [{"tool": "alttool", "libexec": "alttool"}, {"tool": "altip-ng", "libexec": "altip"}, {"tool": None, "libexec": "altip"}]
# a linked name (not in the ZIP; customize.sh hardlinks it to alttool): its size cell is alttool's
tools.append({"tool": "altlink", "libexec": "altlink", "link": "alttool"})
if os.environ.get("ALT_EXTRA_TOOL"): tools.append({"tool": "altnew", "libexec": "altip"})
# ALT_DROP_TOOL: a README row (altip-ng) whose command the build no longer has
if os.environ.get("ALT_DROP_TOOL"): tools = [t for t in tools if t["tool"] != "altip-ng"]
json.dump({"version": tag, "versionCode": 909001, "zipUrl": f"{url}/releases/download/{tag}/{os.path.basename(z)}"},
          open("dist/update.json", "w"))
json.dump({"version": tag, "versionCode": 909001, "host_check_errors": 0, "zip_bytes": os.path.getsize(z),
           "unpacked_mb": 0.1, "tools": tools}, open("dist/MANIFEST-v2.json", "w"))
PY
# ./build-ndk.sh mounts the clone into the builder: no file in it may hold a token
grep -rlF -e "$ALT_TEST_TOKEN" -e "$ALT_TEST_GH_TOKEN" . > "$STATE/build-tokenfiles" 2>/dev/null || true
cd dist && sha256sum android-linux-tools-v9.9-r1.zip > android-linux-tools-v9.9-r1.zip.sha256
# ALT_BAD_SHA: a .sha256 file that does not match the ZIP
if [ -n "${ALT_BAD_SHA:-}" ]; then printf '%064d  android-linux-tools-v9.9-r1.zip\n' 0 > android-linux-tools-v9.9-r1.zip.sha256; fi
env > "$STATE/build-env"
EOF
  chmod +x "$h/repo/build-ndk.sh"
  cat > "$h/bin/git" <<'EOF'
#!/usr/bin/env bash
# records argv; the forge's refs are files in $STATE (remote-main: sha of main, remote-tags: one line per tag):
# ls-remote answers from them, push updates them (FORGE_MODE main_moved: main is another commit, push_main_fail:
# the push of main is rejected, tag_push_fail: the push of the tag is rejected, tag_push_lost: the tag is pushed
# but git fails (reply lost), tag_push_noask: like tag_push_lost and every later ls-remote of the tag fails,
# tag_push_foreign: rejected because another tag of that name is there,
# tag_delete_fail: deleting the tag is rejected); remote-tags lines are "tag commit tag-object", ls-remote prints
# the tag object as git does for an annotated tag; workflow mode (WF=1): clone/checkout faked
printf 'git %s\n' "$*" >> "$STATE/argv"
[ -z "${RELEASE_TOKEN:-}${GH_RELEASE_TOKEN:-}" ] || echo "git $1 has a token in its environment" >> "$STATE/childenv"
a=("$@"); sub=; auth=none; i=0
while [ "$i" -lt "${#a[@]}" ]; do
  case ${a[$i]} in
    -c) [ "${a[$((i + 1))]}" = "http.extraHeader=Authorization: token $ALT_TEST_TOKEN" ] && auth=argv; i=$((i + 2)) ;;
    -*) i=$((i + 1)) ;;
    *) sub=${a[$i]}; break ;;
  esac
done
printf '%s lowspeed=%s/%s\n' "$sub" "${GIT_HTTP_LOW_SPEED_LIMIT:-}" "${GIT_HTTP_LOW_SPEED_TIME:-}" >> "$STATE/gitenv"
[ "${GIT_CONFIG_COUNT:-}" = 1 ] && [ "${GIT_CONFIG_KEY_0:-}" = http.extraHeader ] &&
  [ "${GIT_CONFIG_VALUE_0:-}" = "Authorization: token $ALT_TEST_TOKEN" ] && auth=env
last=${a[-1]}
case "$sub:${WF:-}" in
  ls-remote:*)
    case " $* " in
      *" https://github.com/"*)
        t=$(awk -v t="${last#refs/tags/}" '$1 == t {print $2}' "$STATE/gh-tags" 2>/dev/null)
        [ -n "$t" ] && printf '%s\t%s\n' "$t" "$last"
        exit 0 ;;
    esac
    case "$last" in
      refs/heads/main) if [ "${FORGE_MODE:-}" = main_moved ]; then m=1111111111111111111111111111111111111111; else m=$(cat "$STATE/remote-main"); fi
                       printf '%s\trefs/heads/main\n' "$m"; exit 0 ;;
      refs/tags/*) [ -e "$STATE/noask" ] && exit 128
                   [ "${GH_MODE:-}" = forge_lsremote_fail ] && [ -e "$STATE/main-pushed" ] && exit 128
                   t=$(awk -v t="${last#refs/tags/}" '$1 == t {print $3}' "$STATE/remote-tags" 2>/dev/null)
                   if [ -z "$t" ]; then case " $* " in *" --exit-code "*) exit 2 ;; *) exit 0 ;; esac; fi
                   printf '%s\t%s\n' "$t" "$last"; exit 0 ;;
    esac
    exit 2 ;;
  push:*)
    echo "push $last auth=$auth" >> "$STATE/calls"
    case "$last" in
      HEAD:refs/heads/main) [ "${FORGE_MODE:-}" = push_main_fail ] && exit 1
                            # push_main_slow: the push hangs (the test signals the release script)
                            [ "${FORGE_MODE:-}" = push_main_slow ] && { echo $$ > "$STATE/slow"; exec sleep 15; }
                            # main_race, main_race_conflict: a foreign commit (the conflict one edits update.json)
                            # lands on the forge's main, in the clone $STATE/foreign, while the release is published,
                            # so the first push is not a fast-forward; a later push must contain the forge's main
                            case "${FORGE_MODE:-}" in main_race|main_race_conflict)
                              if [ ! -e "$STATE/raced" ]; then
                                touch "$STATE/raced"
                                b=$(cat "$STATE/remote-main")
                                "$REAL_GIT" clone -q --no-checkout . "$STATE/foreign" &&
                                  (cd "$STATE/foreign" && "$REAL_GIT" checkout -q -B main "$b" &&
                                   if [ "$FORGE_MODE" = main_race_conflict ]; then echo '{"foreign": 1}' > update.json; else echo foreign > foreign.txt; fi &&
                                   "$REAL_GIT" add -A && "$REAL_GIT" -c user.name=f -c user.email=f@example.invalid commit -qm foreign) &&
                                  "$REAL_GIT" -C "$STATE/foreign" rev-parse HEAD > "$STATE/remote-main"
                                exit 1
                              fi
                              "$REAL_GIT" merge-base --is-ancestor "$(cat "$STATE/remote-main")" HEAD || exit 1 ;;
                            esac
                            touch "$STATE/main-pushed"
                            "$REAL_GIT" rev-parse HEAD > "$STATE/remote-main" ;;
      refs/tags/*) [ "${FORGE_MODE:-}" = tag_push_fail ] && exit 1
                   if [ "${FORGE_MODE:-}" = tag_push_foreign ]; then
                     printf '%s %s %s\n' "${last#refs/tags/}" "$(printf '2%.0s' $(seq 40))" "$(printf '3%.0s' $(seq 40))" >> "$STATE/remote-tags"
                     exit 1
                   fi
                   echo "${last#refs/tags/} $("$REAL_GIT" rev-parse "$last^{commit}") $("$REAL_GIT" rev-parse "$last")" >> "$STATE/remote-tags"
                   [ "${FORGE_MODE:-}" = tag_push_lost ] && exit 1
                   [ "${GH_MODE:-}" = tag_never ] || echo "${last#refs/tags/} $("$REAL_GIT" rev-parse "$last")" >> "$STATE/gh-tags"
                   [ "${FORGE_MODE:-}" = tag_push_noask ] && { touch "$STATE/noask"; exit 1; } ;;
      :refs/tags/*) [ "${FORGE_MODE:-}" = tag_delete_fail ] && exit 1
                    awk -v t="${last#:refs/tags/}" '$1 != t' "$STATE/remote-tags" > "$STATE/remote-tags.new"
                    mv "$STATE/remote-tags.new" "$STATE/remote-tags"
                    # the push mirror deletes it on GitHub too
                    awk -v t="${last#:refs/tags/}" '$1 != t' "$STATE/gh-tags" > "$STATE/gh-tags.new" 2>/dev/null
                    mv "$STATE/gh-tags.new" "$STATE/gh-tags" ;;
    esac
    exit 0 ;;
  fetch:*)
    # the forge's main: only the main_race modes have one to fetch (the clone $STATE/foreign)
    echo "fetch $last auth=$auth" >> "$STATE/calls"
    case "${FORGE_MODE:-}" in main_race|main_race_conflict) exec "$REAL_GIT" fetch -q "$STATE/foreign" "$last" ;; esac
    exit 1 ;;
  clone:1)
    echo "clone auth=$auth" >> "$STATE/calls"
    mkdir -p "${a[-1]}/ci"
    printf '%s\n' 'if [ -n "${RELEASE_TOKEN:-}" ]; then t=set; else t=unset; fi' \
      'if [ -n "${GH_RELEASE_TOKEN:-}" ]; then g=set; else g=unset; fi' \
      'echo "script ran token=$t ghtoken=$g cache=${ALT_BUILD_CACHE:-}" >> "$STATE/calls"' > "${a[-1]}/ci/module-release.sh"
    exit 0 ;;
  checkout:1) exit 0 ;;
esac
exec "$REAL_GIT" "$@"
EOF
  cat > "$h/bin/curl" <<'EOF'
#!/usr/bin/env python3
# the forge: state in $STATE/forge.json; one line per call in $STATE/calls (method, path, how the token came)
import json, os, shutil, stat, sys
st = os.environ["STATE"]
mode = os.environ.get("FORGE_MODE", "ok")
want = "Authorization: token " + os.environ["ALT_TEST_TOKEN"]
ghwant = "Authorization: Bearer " + os.environ.get("ALT_TEST_GH_TOKEN", "-")
ghmode = os.environ.get("GH_MODE", "ok")
with open(st + "/argv", "a") as f:
    f.write("curl " + " ".join(sys.argv[1:]) + "\n")
if os.environ.get("RELEASE_TOKEN") or os.environ.get("GH_RELEASE_TOKEN"):
    open(st + "/childenv", "a").write("curl has a token in its environment\n")
sp = st + "/forge.json"
s = json.load(open(sp)) if os.path.exists(sp) else {"draft": None, "assets": {}}
args, meth, out, wfmt, form, url, auth, fm, dm, data = sys.argv[1:], "GET", None, None, None, None, "none", "-", "-", None
i = 0
while i < len(args):
    a = args[i]
    if a in ("-X", "-H", "-o", "-w", "-d", "-F", "--retry", "--connect-timeout", "--speed-limit", "--speed-time", "--data-binary"):
        v = args[i + 1]
        i += 2
        if a == "-X": meth = v
        elif a == "-o": out = v
        elif a == "-w": wfmt = v
        elif a == "-F": form = v
        elif a == "--data-binary": data = v
        elif a == "-H" and v.startswith("@"):
            p = v[1:]
            c = open(p).read().strip()
            if c in (want, ghwant):
                auth = "file" if c == want else "ghfile"
                fm = "%o" % stat.S_IMODE(os.stat(p).st_mode)
                dm = "%o" % stat.S_IMODE(os.stat(os.path.dirname(os.path.abspath(p))).st_mode)
        elif a == "-H" and v in (want, ghwant):
            auth = "argv"
        continue
    if a.startswith("https://"): url = a
    i += 1
api = "https://forge.example.invalid/api/v1/repos/o/r"
path = url[len(api):] if url.startswith(api) else url
with open(st + "/calls", "a") as f:
    f.write(f"{meth} {path} auth={auth} fmode={fm} dmode={dm}\n")
with open(st + "/opts", "a") as f:
    f.write(f"{meth} {path} retry={'--retry' in args} bounded={'--connect-timeout' in args and '--speed-time' in args}\n")
def save(): json.dump(s, open(sp, "w"))
def reply(obj): print(json.dumps(obj)); save(); sys.exit(0)
def fail(rc, body=""): save(); body and print(body); sys.exit(rc)
tag = "v9.9-r1"
# GitHub (api, uploads, public download): state in $STATE/gh.json, uploaded files gh-asset-<name>
gp = st + "/gh.json"
zipn = f"android-linux-tools-{tag}.zip"
if os.path.exists(gp): g = json.load(open(gp))
elif ghmode == "complete": g = {"rel": {"id": 3, "draft": False, "assets": {zipn: 1, zipn + ".sha256": 1}}}
elif ghmode == "partial": g = {"rel": {"id": 3, "draft": False, "assets": {zipn: 1}}}
elif ghmode == "existing_draft": g = {"rel": {"id": 3, "draft": True, "assets": {}}}
else: g = {"rel": None}
def gsave(): json.dump(g, open(gp, "w"))
# ALT_HOLD_CLEANUP=1: the draft check of a cleanup (GET of the release by id) writes $STATE/held and waits for
# $STATE/go (at most 15 s), so the test can signal the script while its cleanup runs
def hold():
    if os.environ.get("ALT_HOLD_CLEANUP") == "1":
        open(st + "/held", "w").write(str(os.getpid()))
        for _ in range(150):
            if os.path.exists(st + "/go"): break
            __import__("time").sleep(0.1)
gapi, gup = "https://api.github.com/repos/gh/r", "https://uploads.github.com/repos/gh/r"
if url.startswith(("https://api.github.com/", "https://uploads.github.com/", "https://github.com/")):
    r = g["rel"]
    def greply(obj): print(json.dumps(obj)); gsave(); sys.exit(0)
    def gfail(rc): gsave(); print('{"message":"stub"}'); sys.exit(rc)
    # the release list, newest first and in pages (per_page, page; GitHub's default 30 per page): GH_OTHER_RELEASES
    # (default 0) releases of other tags, then TAG's release
    if meth == "GET" and url.startswith(gapi + "/releases?"):
        q = dict(kv.split("=", 1) for kv in url.split("?", 1)[1].split("&"))
        per, page = int(q.get("per_page", 30)), int(q.get("page", 1))
        rels = [{"id": 1000 + k, "tag_name": "v0.0-r%d" % k, "draft": False, "assets": []}
                for k in range(int(os.environ.get("GH_OTHER_RELEASES", "0")))]
        if r is not None and not r.get("deleted"):
            rels.append({"id": r["id"], "tag_name": tag, "draft": r["draft"], "assets": [{"name": n} for n in r["assets"]]})
        greply(rels[(page - 1) * per:page * per])
    if meth == "POST" and url == gapi + "/releases":
        if ghmode == "create_fail": gfail(22)
        # GitHub refuses a second release for a tag (422 already_exists)
        if r is not None and not r.get("deleted"): gfail(22)
        g["rel"] = {"id": 11, "draft": True, "assets": {}, "body": json.loads(args[args.index("-d") + 1])["body"]}
        # create_slow / upload_slow: the request is applied, then the reply hangs (the test signals the script)
        if ghmode == "create_slow": gsave(); open(st + "/slow", "w").write(str(os.getpid())); __import__("time").sleep(15)
        greply({"id": 11})
    if meth == "POST" and r and url.startswith(gup + "/releases/%d/assets?name=" % r["id"]):
        name = url.split("=", 1)[1]
        if ghmode in ("upload_fail", "upload_delete_fail") and name.endswith(".sha256"): gfail(22)
        if ghmode == "upload_slow": gsave(); open(st + "/slow", "w").write(str(os.getpid())); __import__("time").sleep(15)
        shutil.copy(data[1:], st + "/gh-asset-" + name)
        r["assets"][name] = os.path.getsize(data[1:])
        greply({"name": name, "size": r["assets"][name]})
    if r and url == gapi + "/releases/%d" % r["id"]:
        # patch_lost: the release is published, the reply is lost; upload_delete_fail: the DELETE is rejected
        if meth == "PATCH" and ghmode == "patch_lost": r["draft"] = False; gsave(); sys.exit(56)
        if meth == "PATCH": r["draft"] = False; greply({"id": r["id"], "draft": False})
        if meth == "DELETE" and ghmode == "upload_delete_fail": gfail(22)
        if meth == "GET": hold(); greply({"id": r["id"], "draft": r["draft"]})
        if meth == "DELETE": r["deleted"] = True; gsave(); sys.exit(0)
    if meth == "GET" and url.startswith(f"https://github.com/gh/r/releases/download/{tag}/"):
        name = url.rsplit("/", 1)[1]
        src = st + "/gh-asset-" + name
        if not os.path.exists(src): src = os.path.join(st, "..", "repo", "dist", name)
        shutil.copy(src, out)
        if ghmode == "download_mismatch": open(out, "ab").write(b"x")
        sys.exit(0)
    print(f"stub curl: unknown GitHub request {meth} {url}", file=sys.stderr)
    sys.exit(99)
tags = {l.split()[0]: l.split()[1] for l in open(st + "/remote-tags")} if os.path.exists(st + "/remote-tags") else {}
if wfmt:
    if path == f"/tags/{tag}": print("200" if tag in tags else "404", end=""); sys.exit(0)
    if path == f"/releases/tags/{tag}": print("200" if s["draft"] is False else "404", end=""); sys.exit(0)
elif meth == "POST" and path == "/releases":
    if mode == "post_fail": fail(22, '{"message":"rejected"}')
    s["draft"] = True
    s["body"] = json.loads(args[args.index("-d") + 1])["body"]
    if mode == "post_lost": fail(56)
    if mode == "post_noid": reply({"id": None})
    reply({"id": 7})
elif meth == "POST" and path.startswith("/releases/7/assets?name="):
    if mode in ("upload_fail", "delete_fail", "tag_delete_fail"): fail(22, '{"message":"upload rejected"}')
    # upload_slow: the upload hangs (the test signals the release script)
    if mode == "upload_slow": save(); open(st + "/slow", "w").write(str(os.getpid())); __import__("time").sleep(15)
    name = path.split("=", 1)[1]
    shutil.copy(form.split("@", 1)[1], st + "/asset-" + name)
    s["assets"][str(len(s["assets"]) + 1)] = name
    reply({"id": len(s["assets"])})
elif meth == "GET" and path.startswith("/releases/7/assets/"):
    name = s["assets"][path.rsplit("/", 1)[1]]
    host = "elsewhere.example.invalid" if mode == "foreign_url" else "forge.example.invalid"
    reply({"browser_download_url": f"https://{host}/o/r/releases/download/{tag}/{name}"})
elif meth == "GET" and path.startswith(f"https://forge.example.invalid/o/r/releases/download/{tag}/"):
    shutil.copy(st + "/asset-" + path.rsplit("/", 1)[1], out)
    if mode == "corrupt": open(out, "ab").write(b"x")
    sys.exit(0)
elif meth == "PATCH" and path == "/releases/7":
    s["draft"] = False
    if mode in ("patch_lost", "get_fail"): fail(56)
    reply({"id": 7, "draft": False})
elif meth == "GET" and path == "/releases/7":
    hold()
    if mode == "get_fail": fail(7)
    reply({"id": 7, "draft": s["draft"]})
elif meth == "DELETE" and path == "/releases/7":
    if mode == "delete_fail": fail(22, '{"message":"delete rejected"}')
    s["draft"] = "deleted"
    fail(0)
elif meth == "GET" and path == f"/releases/tags/{tag}":
    if s["draft"] is not False: fail(22, '{"message":"not found"}')
    reply({"tag_name": tag, "draft": False, "body": s.get("body", "")})
elif meth == "GET" and path == f"/tags/{tag}":
    if tag not in tags: fail(22, '{"message":"not found"}')
    reply({"commit": {"sha": tags[tag]}})
print(f"stub curl: unknown request {meth} {url}", file=sys.stderr)
sys.exit(99)
EOF
  # mktemp (the private dir of both scripts) records a token in its environment as the git and curl stubs do
  cat > "$h/bin/mktemp" <<'EOF'
#!/usr/bin/env bash
[ -z "${RELEASE_TOKEN:-}${GH_RELEASE_TOKEN:-}" ] || echo "mktemp has a token in its environment" >> "${STATE:-/dev/null}/childenv"
exec /usr/bin/mktemp "$@"
EOF
  chmod +x "$h/bin/git" "$h/bin/curl" "$h/bin/mktemp"
  (cd "$h/repo" && "$REAL_GIT" init -q -b main && "$REAL_GIT" add -A &&
    "$REAL_GIT" -c user.name=t -c user.email=t@example.invalid commit -qm fixture &&
    "$REAL_GIT" remote add origin https://forge.example.invalid/o/r.git &&
    "$REAL_GIT" rev-parse HEAD > "$h/state/remote-main") || { echo "tests: fixture repo failed" >&2; exit 2; }
  echo "$h"
}
# run_release H MODE: run the script in H/repo against the stub forge in MODE; prints its exit code
run_release() {
  (cd "$1/repo" && printf -v RELEASE_TOKEN %s "$tok" && printf -v GH_RELEASE_TOKEN %s "$ghtok" &&
    export RELEASE_TOKEN GH_RELEASE_TOKEN &&
    PATH="$1/bin:$PATH" TMPDIR="$1/tmp" STATE="$1/state" FORGE_MODE=$2 REAL_GIT=$REAL_GIT ALT_TEST_TOKEN=$tok \
    ALT_TEST_GH_TOKEN=$ghtok GH_MODE=${GH_MODE:-ok} GH_REPO=gh/r GH_TAG_WAIT=${GH_TAG_WAIT:-5} GH_TAG_POLL=1 \
    SERVER_URL=https://forge.example.invalid REPOSITORY=o/r ALT_BUILD_CACHE="$1/cache" bash ci/module-release.sh) > "$1/out.txt" 2>&1
  echo $?
}
# draft H: the release's state on the stub forge (True, False, deleted, None)
draft() { python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1]))["draft"])' "$1/state/forge.json"; }

case_ok() {
  local h rc sha; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" ok)
  if [ "$rc" = 0 ] && [ "$(draft "$h")" = False ] && grep -q "published $TAG" "$h/out.txt" && ! grep -q '^DELETE' "$h/state/calls"; then
    ok "release: published, nothing deleted"
  else
    bad "release: rc=$rc draft=$(draft "$h"): $(tail -3 "$h/out.txt")"
  fi
  # the release text (Forgejo, and the GitHub copy) ends with the sha256 of the ZIP, here measured on the ZIP itself
  sha=$(sha256sum "$h/repo/dist/android-linux-tools-$TAG.zip" | cut -d' ' -f1)
  if python3 -I -c 'import json,sys
want = "\nSHA-256 of `android-linux-tools-%s.zip`: `%s`" % (sys.argv[3], sys.argv[4])
f, g = json.load(open(sys.argv[1]))["body"], json.load(open(sys.argv[2]))["rel"]["body"]
sys.exit(0 if f.endswith(want) and g == f else 1)' "$h/state/forge.json" "$h/state/gh.json" "$TAG" "$sha"; then
    ok "release text: ends with the ZIP's sha256 (Forgejo and GitHub)"
  else
    bad "release text without the ZIP's sha256 $sha: $(python3 -I -c 'import json,sys;print(json.load(open(sys.argv[1])).get("body","")[-160:])' "$h/state/forge.json" | tr '\n' '|')"
  fi
  rm -rf "$h"
}

# F1: the draft request fails (rejected, or applied with the reply lost): the error names the tag and says
# the forge may hold a draft to check by hand
case_draft_request() {
  local h rc m; m=$1; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" "$m")
  if [ "$rc" = 1 ] && grep -q "ERROR: .*the forge may hold a draft release for tag $TAG, check https://forge.example.invalid/o/r/releases by hand" "$h/out.txt" &&
    ! grep -q -e '^DELETE' -e '^GET /releases/[0-9]' "$h/state/calls"; then
    ok "draft request ($m): rc=1, the error names $TAG and the draft to check, no cleanup call"
  else
    bad "draft request ($m): rc=$rc, no draft warning or a cleanup call: $(tail -2 "$h/out.txt")"
  fi
  rm -rf "$h"
}

# F2: a failure after the draft exists deletes it only when the forge confirms it is still a draft; the exit
# code is the failing step's
case_cleanup() {
  local h rc m=$1 want_rc=$2 want=$3; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" "$m")
  if [ "$rc" = "$want_rc" ] && [ "$(draft "$h")" = "$want" ]; then
    case "$want" in
      deleted) ok "cleanup ($m): rc=$rc, the draft is deleted" ;;
      *) if grep -q "release 7 ($TAG) not deleted: .*check https://forge.example.invalid/o/r/releases by hand" "$h/out.txt"; then
           ok "cleanup ($m): rc=$rc, release not deleted and named to check by hand"
         else bad "cleanup ($m): kept, but no check-by-hand line: $(tail -2 "$h/out.txt")"; fi ;;
    esac
  else
    bad "cleanup ($m): rc=$rc (want $want_rc), release $(draft "$h") (want $want): $(grep -c '^DELETE' "$h/state/calls") DELETE calls"
  fi
  rm -rf "$h"
}

# reads retry every error (a connection reset too), changes are never retried
case_retry_flags() {
  local h rc badl; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" ok)
  badl=$(grep '^curl ' "$h/state/argv" | python3 -I -c '
import sys
for l in sys.stdin:
    a = l.split()
    meth = a[a.index("-X") + 1] if "-X" in a else "GET"
    if meth != "GET" and ("--retry" in a or "--retry-all-errors" in a):
        print("retried %s: %s" % (meth, l.strip()[:120]))
    elif "--retry" in a and "--retry-all-errors" not in a:
        print("--retry without --retry-all-errors: %s" % l.strip()[:120])
')
  if [ "$rc" = 0 ] && [ -z "$badl" ] && grep -q -- '--retry-all-errors' "$h/state/argv"; then
    ok "retry flags: every retried read has --retry-all-errors, no POST/PATCH/DELETE is retried"
  else
    bad "retry flags: rc=$rc $(echo "${badl:-no curl call with --retry-all-errors}" | head -3 | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# F3: the token is in no git or curl command line and in no output; curl gets it from a 0600 file in a 0700
# dir that is gone after the run, git push from the environment
case_token() {
  local h rc m calls bad_calls; m=$1; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" "$m")
  calls=$(grep -c . "$h/state/calls")
  # the forge token only to the forge, the GitHub token only to api/uploads.github.com, public downloads anonymous
  bad_calls=$(grep -v -E -e '^[A-Z]+ (/|https://forge\.example\.invalid/)[^ ]* auth=file fmode=600 dmode=700$' \
    -e '^[A-Z]+ https://(api|uploads)\.github\.com/[^ ]* auth=ghfile fmode=600 dmode=700$' \
    -e '^GET https://github\.com/gh/r/releases/download/[^ ]* auth=none' -e '^push [^ ]* auth=env$' "$h/state/calls")
  if grep -qF -e "$tok" -e "$ghtok" "$h/state/argv" "$h/out.txt"; then
    bad "token ($m): in a command line or the output: $(grep -hF -e "$tok" -e "$ghtok" "$h/state/argv" "$h/out.txt" | cut -c1-60 | head -3)"
  elif [ -n "$bad_calls" ]; then
    bad "token ($m): calls without the token from a private file or the environment: $(echo "$bad_calls" | head -3)"
  elif [ -n "$(ls -A "$h/tmp")" ]; then
    bad "token ($m): left in TMPDIR: $(ls -A "$h/tmp")"
  else
    ok "token ($m, rc=$rc): not in $(grep -c '^curl\|^git' "$h/state/argv") git/curl command lines or the output; $calls forge calls authenticated off argv"
  fi
  rm -rf "$h"
}

# the build (./build-ndk.sh and everything it starts: docker, the compilers) does not get the token
case_build_env() {
  local h rc; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" ok)
  if [ ! -s "$h/state/build-env" ]; then
    bad "build env: the stub build did not run (rc=$rc): $(tail -n 2 "$h/out.txt")"
  elif grep -v -e '^ALT_TEST_TOKEN=' -e '^ALT_TEST_GH_TOKEN=' "$h/state/build-env" | grep -qF -e "$tok" -e "$ghtok"; then
    bad "build env: a token is in the environment of ./build-ndk.sh: $(grep -v -e '^ALT_TEST_TOKEN=' -e '^ALT_TEST_GH_TOKEN=' "$h/state/build-env" | grep -F -e "$tok" -e "$ghtok" | cut -d= -f1 | tr '\n' ' ')"
  elif [ -s "$h/state/build-tokenfiles" ]; then
    bad "build env: a file in the clone holds a token while ./build-ndk.sh runs: $(tr '\n' ' ' < "$h/state/build-tokenfiles")"
  else
    ok "build env: ./build-ndk.sh runs without the token in its environment or in a file of the clone (rc=$rc)"
  fi
  rm -rf "$h"
}

# F3: the workflow's clone and checkout carry no token, not even in their environment; the release script still gets
# it in its environment
case_workflow() {
  local h; h=$(new_fixture) || exit 2
  mkdir -p "$h/wf" "$h/home"
  python3 -I - "$ALT_TREE/.forgejo/workflows/module-release.yml" > "$h/run.sh" <<'PY2'
import sys, textwrap
lines = open(sys.argv[1]).read().splitlines()
i = next(n for n, l in enumerate(lines) if l.strip() == "run: |")
ind = len(lines[i]) - len(lines[i].lstrip())
body = []
for l in lines[i + 1:]:
    if l.strip() and len(l) - len(l.lstrip()) <= ind:
        break
    body.append(l)
# literal env values of the step (the ${{ }} ones are set by the harness below), exported before the run block
env = [l.strip() for l in lines[:i] if ":" in l and not l.strip().startswith("#")]
for l in env[env.index("env:") + 1:] if "env:" in env else []:
    k, v = (x.strip() for x in l.split(":", 1))
    if k.isidentifier() and v and "${{" not in v:
        print("export %s=%s" % (k, v))
print(textwrap.dedent("\n".join(body)))
PY2
  # the step's env maps both secrets (the ${{ }} values are set by this harness)
  local secrets
  secrets=$(grep -cE '^ +(RELEASE_TOKEN: \$\{\{ secrets\.MODULE_RELEASE_TOKEN \}\}|GH_RELEASE_TOKEN: \$\{\{ secrets\.GH_RELEASE_TOKEN \}\})$' "$ALT_TREE/.forgejo/workflows/module-release.yml")
  (cd "$h/wf" && printf -v RELEASE_TOKEN %s "$tok" && printf -v GH_RELEASE_TOKEN %s "$ghtok" && export RELEASE_TOKEN GH_RELEASE_TOKEN &&
    PATH="$h/bin:$PATH" HOME="$h/home" STATE="$h/state" WF=1 REAL_GIT=$REAL_GIT ALT_TEST_TOKEN=$tok \
    SERVER_URL=https://forge.example.invalid REPOSITORY=o/r BASE_SHA=0123abcd bash "$h/run.sh") > "$h/out.txt" 2>&1
  if grep -qF -e "$tok" -e "$ghtok" "$h/state/argv" "$h/out.txt"; then
    bad "workflow: token in a command line: $(grep -hF -e "$tok" -e "$ghtok" "$h/state/argv" | cut -c1-60 | head -2)"
  elif [ "$secrets" != 2 ]; then
    bad "workflow: the step does not pass both MODULE_RELEASE_TOKEN and GH_RELEASE_TOKEN ($secrets of 2 env lines)"
  elif [ -s "$h/state/childenv" ]; then
    bad "workflow: a token is in the environment of the clone or checkout: $(head -n 2 "$h/state/childenv" | tr '\n' ' ')"
  elif ! grep -qx 'clone lowspeed=1/120' "$h/state/gitenv"; then
    bad "workflow: the clone has no stall limit: $(grep '^clone' "$h/state/gitenv")"
  elif grep -qx "script ran token=set ghtoken=set cache=$h/home/.cache/android-linux-tools" "$h/state/calls" && grep -q '^clone ' "$h/state/calls"; then
    ok "workflow: clone and checkout without the token, release script gets it in its environment"
  else
    bad "workflow: the run block did not clone and run the release script: $(cat "$h/state/calls" "$h/out.txt" | head -3)"
  fi
  rm -rf "$h"
}

# an uploaded asset that differs when downloaded back: rc=1, the draft is deleted, no downloaded copy is left
case_corrupt() {
  local h rc left; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" corrupt)
  left=$(cd "$h/repo" && ls -d .work/back-* 2>/dev/null)
  if [ "$rc" = 1 ] && [ "$(draft "$h")" = deleted ] && [ -z "$left" ] && grep -q 'differs from dist/' "$h/out.txt"; then
    ok "corrupt upload: rc=1, draft deleted, no downloaded copy left in .work"
  else
    bad "corrupt upload: rc=$rc, release $(draft "$h"), left: ${left:-none}"
  fi
  rm -rf "$h"
}

# only reads are retried: a retried POST, PATCH or DELETE could repeat a change (a second draft or asset)
case_retry() {
  local h rc m=$1 writes; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" "$m")
  writes=$(grep -v '^GET ' "$h/state/opts" | grep -v 'retry=False ')
  if [ -z "$writes" ] && grep -q '^GET .* retry=True ' "$h/state/opts" && ! grep -q '^GET .* retry=False ' "$h/state/opts"; then
    ok "retry ($m, rc=$rc): every GET retried, no POST/PATCH/DELETE retried"
  else
    bad "retry ($m): $(echo "${writes:-a GET without --retry}" | head -n 3 | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# every forge call is bounded: connect timeout and a stall limit (no call may hang the job)
case_bounded() {
  local h rc m=$1 unb; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" "$m")
  unb=$(grep -v 'bounded=True$' "$h/state/opts"; grep -E '^(ls-remote|push) ' "$h/state/gitenv" | grep -v 'lowspeed=1/120$')
  if [ -z "$unb" ] && [ -s "$h/state/opts" ] && grep -q '^push ' "$h/state/gitenv"; then
    ok "bounded ($m, rc=$rc): $(grep -c . "$h/state/opts") forge calls with a connect timeout and a stall limit, git ls-remote/push with a stall limit"
  else
    bad "bounded ($m): calls without --connect-timeout/--speed-time: $(echo "$unb" | head -n 3 | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# order (after the early check that the tag is new): tag pushed first, then draft, uploads, the forge's tag checked, publish, and main pushed last
case_order() {
  local h rc seq; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" ok)
  seq=$(sed -n -e 's|^\(push [^ ]*\) .*|\1|p' -e 's|^\(POST /releases\) .*|\1|p' -e 's|^\(POST /releases/7/assets\)?.*|\1|p' \
        -e 's|^\(GET /tags/[^ ]*\) .*|\1|p' -e 's|^\(PATCH /releases/7\) .*|\1|p' "$h/state/calls" | uniq | tr '\n' ',')
  if [ "$rc" = 0 ] && [ "$seq" = "GET /tags/$TAG,push refs/tags/$TAG,POST /releases,POST /releases/7/assets,GET /tags/$TAG,PATCH /releases/7,push HEAD:refs/heads/main," ] &&
    [ "$(cat "$h/state/remote-main")" = "$(cd "$h/repo" && "$REAL_GIT" rev-parse "$TAG^{commit}")" ]; then
    ok "order: tag, draft, uploads, tag check, publish, then main (update.json) last"
  else
    bad "order: rc=$rc sequence $seq"
  fi
  rm -rf "$h"
}

# a failure before publish never moves main; the pushed tag is deleted when no release can be on it (no draft
# request sent, or the draft deleted), else kept and named to check by hand
case_no_main() {
  local h rc m=$1 tag_want=$2 base tags; h=$(new_fixture) || exit 2
  base=$(cat "$h/state/remote-main")
  rc=$(run_release "$h" "$m")
  tags=$(awk '{print $1}' "$h/state/remote-tags" 2>/dev/null)
  if [ "$rc" = 0 ] || grep -q '^push HEAD:refs/heads/main' "$h/state/calls" || [ "$(cat "$h/state/remote-main")" != "$base" ]; then
    bad "no main ($m): rc=$rc, main pushed or moved: $(grep '^push' "$h/state/calls" | tr '\n' ' ')"
  elif [ "$tag_want" = deleted ] && [ -z "$tags" ] && grep -q "deleted tag $TAG on the forge; main was not moved" "$h/out.txt"; then
    ok "no main ($m): rc=$rc, main not pushed, tag deleted"
  elif [ "$tag_want" = kept ] && [ "$tags" = "$TAG" ] && grep -q "tag $TAG kept on the forge: a release may be on it" "$h/out.txt"; then
    ok "no main ($m): rc=$rc, main not pushed, tag kept and named to check by hand"
  else
    bad "no main ($m): tag on the forge '${tags:-none}' (want $tag_want): $(tail -n 2 "$h/out.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}

# after a failure before publish the same version runs again from a fresh clone (nothing on the forge blocks it)
case_rerun() {
  local h rc1 rc2 first; h=$(new_fixture) || exit 2
  first=$(cat "$h/state/remote-main")
  rc1=$(run_release "$h" upload_fail)
  (cd "$h/repo" && "$REAL_GIT" tag -d "$TAG" >/dev/null 2>&1; "$REAL_GIT" reset -q --hard "$first" && rm -rf dist)
  rc2=$(run_release "$h" ok)
  if [ "$rc1" = 1 ] && [ "$rc2" = 0 ] && [ "$(draft "$h")" = False ]; then
    ok "rerun after a failed upload: the same version publishes"
  else
    bad "rerun: first rc=$rc1, second rc=$rc2, release $(draft "$h"): $(tail -n 1 "$h/out.txt")"
  fi
  rm -rf "$h"
}

# published, but the push of main is rejected: the release stays, the error says main still names the old version
case_push_main_fail() {
  local h rc; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" push_main_fail)
  if [ "$rc" = 1 ] && [ "$(draft "$h")" = False ] && ! grep -q '^DELETE' "$h/state/calls" &&
    grep -q "release $TAG is published, but the push of main did not finish: .*push [0-9a-f]* to main by hand (if main moved, merge main of the forge into it first), then copy the release to the GitHub mirror from this clone" "$h/out.txt" &&
    grep -qF "SERVER_URL=https://forge.example.invalid REPOSITORY=o/r bash ci/github-copy.sh $TAG" "$h/out.txt" &&
    ! grep -q 'github\.com' "$h/state/calls"; then
    ok "main push rejected after publish: rc=1, release kept, error names both hand steps (main, then the GitHub copy)"
  else
    bad "main push rejected: rc=$rc, release $(draft "$h"): $(tail -n 1 "$h/out.txt")"
  fi
  rm -rf "$h"
}

# main moved while the release was published (a push landed after the check of main): the script fetches main, merges
# it into the release commit and pushes again, so the forge's main has the foreign commit and the tag, and
# update.json names the release; a foreign edit of update.json does not merge: rc=1 with the hand step
case_main_race() {
  local h rc m; m=$1; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" "$m")
  local main rel; main=$(cat "$h/state/remote-main"); rel=$(cd "$h/repo" && "$REAL_GIT" rev-parse "$TAG^{commit}")
  if [ "$m" = main_race ]; then
    if [ "$rc" = 0 ] && [ "$(draft "$h")" = False ] && grep -q "pushed main $main" "$h/out.txt" &&
       (cd "$h/repo" && "$REAL_GIT" merge-base --is-ancestor "$rel" "$main" && "$REAL_GIT" merge-base --is-ancestor "$(cd "$h/state/foreign" && "$REAL_GIT" rev-parse HEAD)" "$main" &&
        "$REAL_GIT" show "$main:update.json" | grep -q "$TAG") &&
       [ "$(grep -c '^push HEAD:refs/heads/main' "$h/state/calls")" = 2 ]; then
      ok "main moved while publishing: fetched, merged, pushed again; main has the foreign commit, the tag and the new update.json"
    else
      bad "main race: rc=$rc, main $main: $(tail -n 3 "$h/out.txt" | tr '\n' ' ')"
    fi
  else
    if [ "$rc" = 1 ] && [ "$(draft "$h")" = False ] && grep -q "does not merge with $rel" "$h/out.txt" &&
       grep -q "release $TAG is published, but the push of main did not finish" "$h/out.txt" &&
       [ -z "$(cd "$h/repo" && "$REAL_GIT" status --porcelain --untracked-files=no)" ]; then
      ok "main moved with a conflicting update.json: rc=1, merge aborted, hand step named"
    else
      bad "main race conflict: rc=$rc: $(tail -n 3 "$h/out.txt" | tr '\n' ' ')"
    fi
  fi
  rm -rf "$h"
}

# the release commit rewrites every per-command libexec size cell from the program the built ZIP packs
# (floor(bytes/1024)), keeps the (=name) note, and leaves the alt-list row; a MANIFEST command without a README row
# stops the run before anything is pushed
case_size_cells() {
  local h rc; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" ok)
  if [ "$rc" = 0 ] && (cd "$h/repo" && "$REAL_GIT" show "$TAG:README.md") > "$h/readme" &&
     grep -qxF '| `alttool` | altrecipe | 1.0 | static | 2 | MIT |' "$h/readme" &&
     grep -qxF '| `altip-ng` | altrecipe | 1.0 | dynamic | 4 (=altip) | MIT |' "$h/readme" &&
     grep -qxF "| \`altlink\` | altrecipe | 1.0 | static | 2 | MIT |" "$h/readme" &&
     grep -qxF '| `alt-list` | (module script) | | | | MIT |' "$h/readme"; then
    ok "release commit: every per-command size cell from the packed program (2 KB, 4 KB with its (=altip) note, a linked name 2 KB of its target)"
  else
    bad "release commit size cells: rc=$rc: $(grep '^| `alt' "$h/readme" 2>/dev/null | tr '\n' ' ')"
  fi
  rm -rf "$h"
  h=$(new_fixture) || exit 2
  rc=$(ALT_EXTRA_TOOL=1 run_release "$h" ok)
  if [ "$rc" = 1 ] && grep -q 'README: no size row for altnew' "$h/out.txt" && ! grep -q '^push ' "$h/state/calls" 2>/dev/null &&
     ! grep -qE '^(POST|PATCH|DELETE) ' "$h/state/calls" 2>/dev/null; then
    ok "release: a command without a README size row stops the run before any push or forge write"
  else
    bad "release without a size row: rc=$rc: $(tail -n 2 "$h/out.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
  h=$(new_fixture) || exit 2
  rc=$(ALT_DROP_TOOL=1 run_release "$h" ok)
  if [ "$rc" = 1 ] && grep -q 'README: row of altip-ng: no program of that command' "$h/out.txt" && ! grep -q '^push ' "$h/state/calls" 2>/dev/null &&
     ! grep -qE '^(POST|PATCH|DELETE) ' "$h/state/calls" 2>/dev/null; then
    ok "release: a README row whose command the build does not pack stops the run before any push or forge write"
  else
    bad "release with a stale README row: rc=$rc: $(tail -n 2 "$h/out.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}
# CHANGELOG.md (update.json's changelog link) must start with this release's bullet: checked before the build,
# nothing is built or sent to the forge
case_changelog() {
  local h rc; h=$(FIX_CL="$1" new_fixture) || exit 2
  rc=$(run_release "$h" ok)
  if [ "$rc" = 1 ] && grep -q "CHANGELOG.md does not start with the bullet '- $TAG: ...'" "$h/out.txt" &&
    [ ! -e "$h/repo/dist" ] && ! grep -q '^POST' "$h/state/calls" 2>/dev/null; then
    ok "changelog ($2): rc=1 before the build, nothing posted"
  else
    bad "changelog ($2): rc=$rc: $(tail -n 2 "$h/out.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}
# README.md History must hold this release's bullet, the dots of the tag taken literally: checked before the build,
# nothing is built or sent to the forge
case_history() {
  local h rc; h=$(FIX_HIST="$1" new_fixture) || exit 2
  rc=$(run_release "$h" ok)
  if [ "$rc" = 1 ] && grep -qF "README.md has no changelog bullet '- $TAG: ...'" "$h/out.txt" &&
    [ ! -e "$h/repo/dist" ] && ! grep -q '^POST' "$h/state/calls" 2>/dev/null; then
    ok "history ($2): rc=1 before the build, nothing posted"
  else
    bad "history ($2): rc=$rc: $(tail -n 2 "$h/out.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}
# the build's .sha256 file must verify against its ZIP (the release text quotes it): a mismatch stops the run before
# any push or forge write
case_bad_sha() {
  local h rc; h=$(new_fixture) || exit 2
  rc=$(ALT_BAD_SHA=1 run_release "$h" ok)
  if [ "$rc" = 1 ] && grep -qF "dist/android-linux-tools-$TAG.zip.sha256 does not verify" "$h/out.txt" &&
     ! grep -q '^push ' "$h/state/calls" 2>/dev/null && ! grep -qE '^(POST|PATCH|DELETE) ' "$h/state/calls" 2>/dev/null; then
    ok "release: a .sha256 file that does not match the ZIP stops the run before any push or forge write"
  else
    bad "release with a wrong .sha256: rc=$rc: $(tail -n 2 "$h/out.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}
case_ok
case_bad_sha
case_history '- v9x9-r1: test change.' "a bullet whose tag differs only where the tag has a dot"
case_history '- v9.9-r0: older release.' "no bullet of this release"
case_changelog $'- v9.9-r0: older release.\n- v9.9-r1: test change.' "older bullet first"
case_changelog '' "no bullet"
case_retry_flags
case_size_cells
case_order
for m in upload_fail:deleted corrupt:deleted foreign_url:deleted main_moved:deleted post_fail:kept post_lost:kept post_noid:kept patch_lost:kept get_fail:kept; do
  case_no_main "${m%:*}" "${m#*:}"
done
case_rerun
case_push_main_fail
case_main_race main_race
case_main_race main_race_conflict
for m in ok upload_fail; do case_retry "$m"; done
for m in ok corrupt; do case_bounded "$m"; done
case_draft_request post_fail
case_draft_request post_lost
case_draft_request post_noid
case_cleanup upload_fail 1 deleted
case_cleanup patch_lost 56 False
case_cleanup get_fail 56 False
for m in ok post_fail post_lost post_noid upload_fail patch_lost get_fail corrupt; do case_token "$m"; done
# a download URL on another host: stop before sending the token there; the draft is deleted
case_foreign_url() {
  local h rc; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" foreign_url)
  if [ "$rc" = 1 ] && [ "$(draft "$h")" = deleted ] && ! grep -q 'elsewhere\.example' "$h/state/calls" &&
    grep -q 'download URL of .* is not on https://forge.example.invalid' "$h/out.txt"; then
    ok "foreign download URL: rc=1, no request to that host, draft deleted"
  else
    bad "foreign download URL: rc=$rc, release $(draft "$h"): $(grep elsewhere "$h/state/calls" | head -n 1) $(tail -n 1 "$h/out.txt")"
  fi
  rm -rf "$h"
}

# cleanup paths not covered above. tag_push_fail / tag_push_lost / tag_push_noask / tag_push_foreign: the tag
# push fails before any draft request; a tag the forge took anyway (lost reply) must not stay behind (a rerun of the
# version would stop at "tag exists"), a tag of that name that is not this run's stays, and when the forge cannot be
# asked the tag is named for a hand check. delete_fail: the draft cannot be deleted: the tag stays and both are
# named. tag_delete_fail: the tag cannot be deleted: named for a hand delete. build_fail: nothing is sent to the
# forge. Every case keeps the failing step's exit code and leaves no private dir.
case_tag_cleanup() {
  local h rc m=$1 want_rc=$2 want_tags=$3 want_line=$4 tags; h=$(new_fixture) || exit 2
  [ "$m" = build_fail ] && printf '%s\n' '#!/usr/bin/env bash' 'exit 3' > "$h/repo/build-ndk.sh"
  rc=$(run_release "$h" "$m")
  tags=$(awk '{print $1}' "$h/state/remote-tags" 2>/dev/null)
  if [ "$rc" != "$want_rc" ] || [ "${tags:-none}" != "$want_tags" ] || ! grep -qF "$want_line" "$h/out.txt" ||
    [ -n "$(ls -A "$h/tmp")" ] || grep -q '^push HEAD:refs/heads/main' "$h/state/calls" 2>/dev/null ||
    { [ "$m" = build_fail ] && grep -qE '^(push|POST|PATCH|DELETE) ' "$h/state/calls" 2>/dev/null; }; then
    bad "cleanup ($m): rc=$rc (want $want_rc), tags on the forge ${tags:-none} (want $want_tags), left in TMPDIR '$(ls -A "$h/tmp")': $(tail -n 2 "$h/out.txt" | tr '\n' ' ')"
  else
    ok "cleanup ($m): rc=$rc, tags on the forge: $want_tags, '$want_line'"
  fi
  rm -rf "$h"
}
case_tag_cleanup tag_push_fail 1 none "ERROR: push of tag $TAG failed"
case_tag_cleanup tag_push_lost 1 none "deleted tag $TAG on the forge (its push had failed); main was not moved"
case_tag_cleanup tag_push_noask 1 "$TAG" "the push of tag $TAG failed and the forge could not be asked for the tag: check https://forge.example.invalid/o/r/tags by hand"
case_tag_cleanup tag_push_foreign 1 "$TAG" "tag $TAG on the forge is not the tag this run made: not deleted"
case_tag_cleanup delete_fail 1 "$TAG" "deleting draft release 7 ($TAG) failed, check https://forge.example.invalid/o/r/releases by hand"
case_tag_cleanup tag_delete_fail 1 "$TAG" "deleting tag $TAG on the forge failed: delete it by hand before running $TAG again"
case_tag_cleanup build_fail 3 none "release $TAG (versionCode 909001)"

# GitHub mirror copy (ci/github-copy.sh, run by module-release.sh last). gh_state H: the stub GitHub release
# ("none", or "<draft|published|deleted> <asset names>"); fpub H: Forgejo release published and main pushed
gh_state() { python3 -I -c 'import json,sys
try: r=json.load(open(sys.argv[1]))["rel"]
except FileNotFoundError: r=None
print("none" if r is None else "%s %s" % ("deleted" if r.get("deleted") else "draft" if r["draft"] else "published", ",".join(sorted(r["assets"]))))' "$1/state/gh.json"; }
fpub() { [ "$(draft "$1")" = False ] && [ "$(cat "$1/state/remote-main")" = "$(cd "$1/repo" && "$REAL_GIT" rev-parse "$TAG^{commit}")" ]; }
GZ="android-linux-tools-$TAG.zip"
retry_line="retry by hand from the release clone, with GH_RELEASE_TOKEN set in the environment: SERVER_URL=https://forge.example.invalid REPOSITORY=o/r bash ci/github-copy.sh $TAG"
# a full copy: published on GitHub with both assets equal to dist/, every GitHub call after the Forgejo publish
# and the push of main, the release text equal to the Forgejo one
case_gh_ok() {
  local h rc first pub main; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" ok)
  first=$(grep -n -m1 -E 'github\.com' "$h/state/calls" | cut -d: -f1)
  pub=$(grep -n -m1 '^PATCH /releases/7 ' "$h/state/calls" | cut -d: -f1)
  main=$(grep -n -m1 '^push HEAD:refs/heads/main ' "$h/state/calls" | cut -d: -f1)
  if [ "$rc" = 0 ] && [ "$(gh_state "$h")" = "published $GZ,$GZ.sha256" ] && cmp -s "$h/state/gh-asset-$GZ" "$h/repo/dist/$GZ" &&
     cmp -s "$h/state/gh-asset-$GZ.sha256" "$h/repo/dist/$GZ.sha256" && [ -n "$first" ] && [ "$first" -gt "${main:-999999}" ] &&
     [ "$main" -gt "${pub:-999999}" ] && grep -q "copied $TAG to the GitHub mirror" "$h/out.txt" &&
     python3 -I -c 'import json,sys;b=json.load(open(sys.argv[1]))["rel"]["body"];sys.exit(0 if b.startswith("Android Linux tools v9.9-r1") and "Changes:" in b else 1)' "$h/state/gh.json"; then
    ok "github copy: published with both assets and the release text, after the Forgejo publish and the push of main"
  else
    bad "github copy: rc=$rc state '$(gh_state "$h")' first GitHub call ${first:-none} after main ${main:-none}: $(tail -n 2 "$h/out.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}
# the GitHub token: in no command line or output, not in the build's environment, from a 0600 file only to
# api/uploads.github.com; the public download carries no token (checked in case_token's call filter as well)
case_gh_token() {
  local h rc n; h=$(new_fixture) || exit 2
  rc=$(run_release "$h" ok)
  n=$(grep -cE '^[A-Z]+ https://(api|uploads)\.github\.com/[^ ]* auth=ghfile fmode=600 dmode=700$' "$h/state/calls")
  if grep -qF "$ghtok" "$h/state/argv" "$h/out.txt" || grep -v '^ALT_TEST_GH_TOKEN=' "$h/state/build-env" | grep -qF "$ghtok" ||
     [ -s "$h/state/childenv" ]; then
    bad "github token: in a command line, the output, the build env or a child's env: $(head -n 2 "$h/state/childenv" 2>/dev/null | tr '\n' ' ')"
  elif [ "$n" -lt 5 ] || grep -E 'github\.com' "$h/state/calls" | grep -vE 'auth=ghfile fmode=600 dmode=700$|^GET https://github\.com/gh/r/releases/download/[^ ]* auth=none' | grep -q .; then
    bad "github token: $n API calls with the token file; other GitHub calls: $(grep -E 'github\.com' "$h/state/calls" | grep -v 'auth=ghfile' | head -n 2 | tr '\n' ' ')"
  else
    ok "github token: $n GitHub API calls from a private 0600 file, downloads anonymous, not in argv, output or the build env (rc=$rc)"
  fi
  rm -rf "$h"
}
# GH_MODE complete: the release is already a full copy: success without any write to GitHub
case_gh_complete() {
  local h rc; h=$(new_fixture) || exit 2
  rc=$(GH_MODE=complete run_release "$h" ok)
  if [ "$rc" = 0 ] && grep -q "already holds $GZ" "$h/out.txt" && ! grep -qE '^(POST|PATCH|DELETE) https://(api|uploads)\.github\.com' "$h/state/calls"; then
    ok "github copy: a complete release on GitHub is left as it is (rc=0, no write)"
  else
    bad "github complete: rc=$rc: $(tail -n 2 "$h/out.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}
# more than one page of GitHub releases (100 per page): TAG's complete release on page 2 is found and left as it is (no
# write); without a release for TAG the copy reads every page and then creates it
case_gh_pages() {
  local h rc; h=$(new_fixture) || exit 2
  rc=$(GH_OTHER_RELEASES=100 GH_MODE=complete run_release "$h" ok)
  if [ "$rc" = 0 ] && grep -q "already holds $GZ" "$h/out.txt" && ! grep -qE '^(POST|PATCH|DELETE) https://(api|uploads)\.github\.com' "$h/state/calls"; then
    ok "github copy: a complete release on the second page of the list is left as it is (rc=0, no write)"
  else
    bad "github copy, release on page 2: rc=$rc, writes: $(grep -cE '^(POST|PATCH|DELETE) https://(api|uploads)\.github\.com' "$h/state/calls"): $(grep ERROR "$h/out.txt" | head -n 1 | cut -c1-200)"
  fi
  rm -rf "$h"
  h=$(new_fixture) || exit 2
  rc=$(GH_OTHER_RELEASES=100 run_release "$h" ok)
  if [ "$rc" = 0 ] && [ "$(gh_state "$h")" = "published $GZ,$GZ.sha256" ] &&
     [ "$(grep -c '^GET https://api\.github\.com/repos/gh/r/releases?per_page=100&page=[12] ' "$h/state/calls")" = 2 ]; then
    ok "github copy: with 100 other releases both list pages are read, then the release is created"
  else
    bad "github copy, 100 other releases: rc=$rc, GitHub '$(gh_state "$h")', list reads: $(grep -c 'releases?per_page' "$h/state/calls"): $(grep ERROR "$h/out.txt" | head -n 1 | cut -c1-200)"
  fi
  rm -rf "$h"
}
# a failed copy: rc=1, the message names the tag and the hand retry, the Forgejo release stays published and main
# pushed, and on GitHub: WANT state ("partial": the existing release untouched, "upload_fail": this run's draft
# deleted, "tag_never": nothing created, "download_mismatch": published release not deleted)
# EXTRA: a further line the output must have (the draft named for a check by hand)
case_gh_fail() {
  local h rc m=$1 want=$2 line=$3 extra=${4:-}; h=$(new_fixture) || exit 2
  rc=$(GH_MODE=$m GH_TAG_WAIT=2 run_release "$h" ok)
  if [ "$rc" = 1 ] && fpub "$h" && [ "$(gh_state "$h")" = "$want" ] && grep -qF "GitHub copy of release $TAG failed: $line" "$h/out.txt" &&
     grep -qF "$retry_line" "$h/out.txt" && grep -q "release $TAG is published on Forgejo and main is pushed, but the copy to the GitHub mirror failed" "$h/out.txt" &&
     { [ -z "$extra" ] || grep -qF "$extra" "$h/out.txt"; } &&
     { [ "$m" = upload_fail ] || [ "$m" = upload_delete_fail ] || ! grep -qE '^DELETE https://api\.github\.com' "$h/state/calls"; } && [ -z "$(ls -A "$h/tmp")" ]; then
    ok "github copy ($m): rc=1, Forgejo release published and main pushed, GitHub $want, retry named"
  else
    bad "github copy ($m): rc=$rc, forgejo $(fpub "$h" && echo published || echo NOT), GitHub '$(gh_state "$h")' (want $want): $(grep -E 'ERROR' "$h/out.txt" | head -n 1 | cut -c1-200)"
  fi
  rm -rf "$h"
}
# a hand retry after a run whose copy timed out: ci/github-copy.sh with GH_RELEASE_TOKEN and the release clone; no
# child (mktemp, git, python3, curl) gets the token in its environment
case_gh_retry() {
  local h rc rc2; h=$(new_fixture) || exit 2
  rc=$(GH_MODE=tag_never GH_TAG_WAIT=1 run_release "$h" ok)
  echo "$TAG $(cd "$h/repo" && "$REAL_GIT" rev-parse "$TAG")" >> "$h/state/gh-tags"
  (cd "$h/repo" && printf -v GH_RELEASE_TOKEN %s "$ghtok" && export GH_RELEASE_TOKEN &&
    PATH="$h/bin:$PATH" TMPDIR="$h/tmp" STATE="$h/state" REAL_GIT=$REAL_GIT ALT_TEST_TOKEN=$tok ALT_TEST_GH_TOKEN=$ghtok \
    GH_REPO=gh/r SERVER_URL=https://forge.example.invalid REPOSITORY=o/r bash ci/github-copy.sh "$TAG") > "$h/retry.txt" 2>&1
  rc2=$?
  if [ "$rc" = 1 ] && [ "$rc2" = 0 ] && [ "$(gh_state "$h")" = "published $GZ,$GZ.sha256" ] && ! grep -qF "$ghtok" "$h/state/argv" "$h/retry.txt" &&
     [ ! -s "$h/state/childenv" ] &&
     grep -q '^GET /releases/tags/v9.9-r1 auth=none' "$h/state/calls" && [ -z "$(ls -A "$h/tmp")" ]; then
    ok "github copy: the hand retry copies the release (release text read anonymously from the forge)"
  else
    bad "github retry: run rc=$rc, retry rc=$rc2, GitHub '$(gh_state "$h")', child env: $(head -n 1 "$h/state/childenv" 2>/dev/null): $(tail -n 2 "$h/retry.txt" | tr '\n' ' ')"
  fi
  rm -rf "$h"
}
# a hand run that fails before the Forgejo release is known to be published (no built assets; no release on the
# forge): rc=1, the retry command, and no claim that the Forgejo release is published or main pushed
case_gh_hand_unknown() {
  local h c rc; h=$(new_fixture) || exit 2
  for c in noassets norelease; do
    [ "$c" = norelease ] && (cd "$h/repo" && ALT_TEST_TOKEN=$tok ALT_TEST_GH_TOKEN=$ghtok STATE="$h/state" bash build-ndk.sh)
    (cd "$h/repo" && printf -v GH_RELEASE_TOKEN %s "$ghtok" && export GH_RELEASE_TOKEN &&
      PATH="$h/bin:$PATH" TMPDIR="$h/tmp" STATE="$h/state" REAL_GIT=$REAL_GIT ALT_TEST_TOKEN=$tok ALT_TEST_GH_TOKEN=$ghtok \
      GH_REPO=gh/r SERVER_URL=https://forge.example.invalid REPOSITORY=o/r bash ci/github-copy.sh "$TAG") > "$h/$c.txt" 2>&1
    rc=$?
    case $c in noassets) why='or its .sha256 missing' ;; norelease) why="cannot read the Forgejo release $TAG" ;; esac
    if [ "$rc" = 1 ] && grep -qF "$retry_line" "$h/$c.txt" && grep -qF "$why" "$h/$c.txt" &&
       ! grep -qi -e 'Forgejo release is published' -e 'main is pushed' "$h/$c.txt"; then
      ok "github copy by hand ($c): rc=1, '$why', retry named, nothing claimed about the Forgejo release or main"
    else
      bad "github copy by hand ($c): rc=$rc: $(grep ERROR "$h/$c.txt" | cut -c1-200)"
    fi
  done
  rm -rf "$h"
}
# a copy stopped by a signal (TERM) while a GitHub request hangs: the failure line with the retry command, and the
# draft deleted (upload_slow: its id is known) or named for a check by hand (create_slow: no id came back)
case_gh_signal() {
  local h m=$1 rc i; h=$(new_fixture) || exit 2
  GH_MODE=tag_never GH_TAG_WAIT=1 run_release "$h" ok >/dev/null
  echo "$TAG $(cd "$h/repo" && "$REAL_GIT" rev-parse "$TAG")" >> "$h/state/gh-tags"
  (cd "$h/repo" && printf -v GH_RELEASE_TOKEN %s "$ghtok" && export GH_RELEASE_TOKEN &&
    PATH="$h/bin:$PATH" TMPDIR="$h/tmp" STATE="$h/state" REAL_GIT=$REAL_GIT ALT_TEST_TOKEN=$tok ALT_TEST_GH_TOKEN=$ghtok \
    GH_MODE=$m GH_REPO=gh/r SERVER_URL=https://forge.example.invalid REPOSITORY=o/r exec bash ci/github-copy.sh "$TAG") > "$h/sig.txt" 2>&1 &
  local pid=$!
  for i in $(seq 100); do [ -s "$h/state/slow" ] && break; sleep 0.2; done
  kill -TERM "$pid"
  wait "$pid"; rc=$?
  [ -s "$h/state/slow" ] && kill "$(cat "$h/state/slow")" 2>/dev/null
  if [ "$rc" != 0 ] && grep -qF "GitHub copy of release $TAG failed: stopped before the end (signal)" "$h/sig.txt" &&
     grep -qF "$retry_line" "$h/sig.txt" && [ -z "$(ls -A "$h/tmp")" ] &&
     case "$m" in
       upload_slow) [ "$(gh_state "$h")" = "deleted " ] && grep -q "deleted the draft release 11 ($TAG) on GitHub" "$h/sig.txt" ;;
       create_slow) grep -qF "GitHub may hold a draft release for $TAG, check https://github.com/gh/r/releases by hand" "$h/sig.txt" ;;
     esac; then
    ok "github copy stopped by TERM ($m): rc=$rc, failure line with the retry command, the draft $( [ "$m" = upload_slow ] && echo deleted || echo named)"
  else
    bad "github copy stopped by TERM ($m): rc=$rc, GitHub '$(gh_state "$h")': $(tr '\n' ' ' < "$h/sig.txt" | cut -c1-300)"
  fi
  rm -rf "$h"
}
# run_release_bg H MODE: run_release in the background; BG_PID is the release script's bash
run_release_bg() {
  (cd "$1/repo" && printf -v RELEASE_TOKEN %s "$tok" && printf -v GH_RELEASE_TOKEN %s "$ghtok" &&
    export RELEASE_TOKEN GH_RELEASE_TOKEN &&
    PATH="$1/bin:$PATH" TMPDIR="$1/tmp" STATE="$1/state" FORGE_MODE=$2 REAL_GIT=$REAL_GIT ALT_TEST_TOKEN=$tok \
    ALT_TEST_GH_TOKEN=$ghtok GH_MODE=${GH_MODE:-ok} GH_REPO=gh/r GH_TAG_WAIT=5 GH_TAG_POLL=1 \
    SERVER_URL=https://forge.example.invalid REPOSITORY=o/r ALT_BUILD_CACHE="$1/cache" exec bash ci/module-release.sh) > "$1/out.txt" 2>&1 &
  BG_PID=$!
}
# the release script stopped by TERM after publish: while the push of main hangs (push_main_slow), the output names
# the push of main and the GitHub copy as hand steps; while the GitHub copy's upload hangs (upload_slow), it names
# the copy, and the copy (its own copy of the header file) still deletes its draft once its request fails
case_release_signal() {
  local h m=$1 gm=$2 rc i st; h=$(new_fixture) || exit 2
  GH_MODE=$gm run_release_bg "$h" "$m"
  for i in $(seq 100); do [ -s "$h/state/slow" ] && break; sleep 0.2; done
  kill -TERM "$BG_PID"
  wait "$BG_PID"; rc=$?
  [ -s "$h/state/slow" ] && kill "$(cat "$h/state/slow")" 2>/dev/null
  if [ "$gm" = upload_slow ]; then
    for i in $(seq 50); do st=$(gh_state "$h"); [ "$st" = "deleted " ] && break; sleep 0.2; done
  fi
  if [ "$rc" != 0 ] && [ "$(draft "$h")" = False ] && grep -qF "bash ci/github-copy.sh $TAG" "$h/out.txt" &&
     case "$m" in
       push_main_slow) grep -q "release $TAG is published, but the push of main did not finish" "$h/out.txt" ;;
       *) [ "$st" = "deleted " ] && grep -q "release $TAG is published on Forgejo and main is pushed, but the copy to the GitHub mirror failed or did not finish" "$h/out.txt" ;;
     esac; then
    ok "release stopped by TERM after publish ($m/$gm): rc=$rc, the hand steps left are named$( [ "$gm" = upload_slow ] && echo ', the GitHub draft is deleted')"
  else
    bad "release stopped by TERM after publish ($m/$gm): rc=$rc, GitHub '$(gh_state "$h")': $(tail -n 3 "$h/out.txt" | tr '\n' ' ' | cut -c1-300)"
  fi
  rm -rf "$h"
}
# Signals to the whole process group, as a terminal sends them (Ctrl-C: INT; terminal closed: HUP) and as a job
# runner may stop a job (TERM). ALT_PG_START DIR CMD...: run CMD in DIR in a new session (own process group, pid =
# pgid) with INT, HUP and TERM at their default action (a job started with & by a non-interactive shell inherits INT
# ignored, and bash cannot trap a signal ignored at its start). Use: VAR=value... python3 -I -c "$ALT_PG_START" ... &
ALT_PG_START='import os, signal, sys
for s in (signal.SIGINT, signal.SIGHUP, signal.SIGTERM): signal.signal(s, signal.SIG_DFL)
os.chdir(sys.argv[1]); os.setsid(); os.execvp(sys.argv[2], sys.argv[2:])'
# pg_wait PID SECONDS: wait for PID at most SECONDS (past that the status is 124), then for the rest of its process
# group (a child such as the GitHub copy may still be cleaning up) within the same bound; whatever is left is killed
pg_wait() {
  local p=$1 n=$(( $2 * 5 )) rc
  while kill -0 "$p" 2>/dev/null && [ "$n" -gt 0 ]; do sleep 0.2; n=$((n - 1)); done
  if kill -0 "$p" 2>/dev/null; then rc=124; else wait "$p" 2>/dev/null; rc=$?; fi
  while kill -0 -- "-$p" 2>/dev/null && [ "$n" -gt 0 ]; do sleep 0.2; n=$((n - 1)); done
  kill -KILL -- "-$p" 2>/dev/null
  [ "$rc" = 124 ] && wait "$p" 2>/dev/null
  return "$rc"
}
# marker H NAME: wait (at most 20 s) until H/state/NAME exists
marker() { local i; for i in $(seq 100); do [ -s "$1/state/$2" ] && return 0; sleep 0.2; done; return 1; }
# gh_pg_start H MODE: ci/github-copy.sh by hand in a new session; PG_PID
gh_pg_start() {
  GH_MODE=tag_never GH_TAG_WAIT=1 run_release "$1" ok >/dev/null
  echo "$TAG $(cd "$1/repo" && "$REAL_GIT" rev-parse "$TAG")" >> "$1/state/gh-tags"
  rm -f "$1/state/slow" "$1/state/held" "$1/state/go"
  GH_RELEASE_TOKEN=$ghtok PATH="$1/bin:$PATH" TMPDIR="$1/tmp" STATE="$1/state" REAL_GIT=$REAL_GIT ALT_TEST_TOKEN=$tok \
    ALT_TEST_GH_TOKEN=$ghtok GH_MODE=$2 GH_REPO=gh/r SERVER_URL=https://forge.example.invalid REPOSITORY=o/r \
    python3 -I -c "$ALT_PG_START" "$1/repo" bash ci/github-copy.sh "$TAG" > "$1/sig.txt" 2>&1 &
  PG_PID=$!
}
# release_pg_start H FORGE_MODE GH_MODE: ci/module-release.sh in a new session; PG_PID
release_pg_start() {
  RELEASE_TOKEN=$tok GH_RELEASE_TOKEN=$ghtok PATH="$1/bin:$PATH" TMPDIR="$1/tmp" STATE="$1/state" FORGE_MODE=$2 \
    REAL_GIT=$REAL_GIT ALT_TEST_TOKEN=$tok ALT_TEST_GH_TOKEN=$ghtok GH_MODE=$3 GH_REPO=gh/r GH_TAG_WAIT=5 GH_TAG_POLL=1 \
    SERVER_URL=https://forge.example.invalid REPOSITORY=o/r ALT_BUILD_CACHE="$1/cache" \
    python3 -I -c "$ALT_PG_START" "$1/repo" bash ci/module-release.sh > "$1/out.txt" 2>&1 &
  PG_PID=$!
}
# the copy stopped by INT or TERM to its process group while a GitHub request hangs: as case_gh_signal
case_gh_signal_pg() {
  local h sig=$1 m=$2 rc; h=$(new_fixture) || exit 2
  gh_pg_start "$h" "$m"
  marker "$h" slow; kill "-$sig" -- "-$PG_PID"
  pg_wait "$PG_PID" 30; rc=$?
  if [ "$rc" != 0 ] && [ "$rc" != 124 ] && grep -qF "GitHub copy of release $TAG failed: " "$h/sig.txt" &&
     grep -qF "$retry_line" "$h/sig.txt" && [ -z "$(ls -A "$h/tmp")" ] &&
     case "$m" in
       upload_slow) [ "$(gh_state "$h")" = "deleted " ] && grep -q "deleted the draft release 11 ($TAG) on GitHub" "$h/sig.txt" ;;
       create_slow) grep -qF "GitHub may hold a draft release for $TAG, check https://github.com/gh/r/releases by hand" "$h/sig.txt" ;;
     esac; then
    ok "github copy stopped by $sig to its process group ($m): rc=$rc, failure line with the retry command, the draft $( [ "$m" = upload_slow ] && echo deleted || echo named)"
  else
    bad "github copy stopped by $sig to its process group ($m): rc=$rc, GitHub '$(gh_state "$h")', left in TMPDIR '$(ls -A "$h/tmp")': $(tr '\n' ' ' < "$h/sig.txt" | cut -c1-300)"
  fi
  rm -rf "$h"
}
# the release script stopped by INT, TERM or HUP to its process group after publish: as case_release_signal
case_release_signal_pg() {
  local h sig=$1 m=$2 gm=$3 rc st; h=$(new_fixture) || exit 2
  release_pg_start "$h" "$m" "$gm"
  marker "$h" slow; kill "-$sig" -- "-$PG_PID"
  pg_wait "$PG_PID" 30; rc=$?
  st=$(gh_state "$h")
  if [ "$rc" != 0 ] && [ "$rc" != 124 ] && [ "$(draft "$h")" = False ] && grep -qF "bash ci/github-copy.sh $TAG" "$h/out.txt" &&
     [ -z "$(ls -A "$h/tmp")" ] &&
     case "$m" in
       push_main_slow) grep -q "release $TAG is published, but the push of main did not finish" "$h/out.txt" ;;
       *) [ "$st" = "deleted " ] && grep -q "release $TAG is published on Forgejo and main is pushed, but the copy to the GitHub mirror failed or did not finish" "$h/out.txt" ;;
     esac; then
    ok "release stopped by $sig to its process group after publish ($m/$gm): rc=$rc, the hand steps left are named$( [ "$gm" = upload_slow ] && echo ', the GitHub draft is deleted')"
  else
    bad "release stopped by $sig to its process group after publish ($m/$gm): rc=$rc, GitHub '$(gh_state "$h")', left in TMPDIR '$(ls -A "$h/tmp")': $(tail -n 3 "$h/out.txt" | tr '\n' ' ' | cut -c1-300)"
  fi
  rm -rf "$h"
}
# HUP (terminal closed) to the process group. twice: while a request inside $(... | ...) hangs, and again while the
# cleanup runs (held at its draft check); during: once, while the cleanup of a failed upload runs. Either way the
# cleanup finishes: the copy deletes its draft and prints the failure line, the release script (before publish)
# deletes its draft and tag, and neither leaves anything in TMPDIR (the token header files).
case_hup_pg() {
  local h what=$1 when=$2 rc ok_state m; h=$(new_fixture) || exit 2
  if [ "$when" = twice ]; then m=upload_slow; else m=upload_fail; fi
  case "$what" in
    copy) ALT_HOLD_CLEANUP=1 gh_pg_start "$h" "$m" ;;
    release) ALT_HOLD_CLEANUP=1 release_pg_start "$h" "$m" ok ;;
  esac
  if [ "$when" = twice ]; then marker "$h" slow; kill -HUP -- "-$PG_PID"; fi
  if ! marker "$h" held; then
    pg_wait "$PG_PID" 1
    bad "HUP to the process group, $when ($what): the cleanup did not start, left in TMPDIR '$(ls -A "$h/tmp")': $(tail -n 2 "$h/out.txt" "$h/sig.txt" 2>/dev/null | tr '\n' ' ' | cut -c1-300)"
    rm -rf "$h"; return
  fi
  kill -HUP -- "-$PG_PID" 2>/dev/null
  touch "$h/state/go"
  pg_wait "$PG_PID" 30; rc=$?
  case "$what" in
    copy) case "$(gh_state "$h")" in deleted*) true ;; *) false ;; esac && grep -qF "GitHub copy of release $TAG failed: " "$h/sig.txt" && grep -qF "$retry_line" "$h/sig.txt" && ok_state=1 ;;
    release) [ "$(draft "$h")" = deleted ] && [ -z "$(awk '{print $1}' "$h/state/remote-tags" 2>/dev/null)" ] &&
             grep -q "deleted draft release 7 ($TAG)" "$h/out.txt" && ok_state=1 ;;
  esac
  if [ "$rc" != 0 ] && [ "$rc" != 124 ] && [ "${ok_state:-}" = 1 ] && [ -z "$(ls -A "$h/tmp")" ]; then
    ok "HUP to the process group, $when ($what): rc=$rc, the cleanup finished$( [ "$what" = copy ] && echo ', GitHub draft deleted' || echo ', draft and tag deleted'), nothing left in TMPDIR"
  else
    bad "HUP to the process group, $when ($what): rc=$rc, GitHub '$(gh_state "$h")', forge $(draft "$h"), left in TMPDIR '$(ls -A "$h/tmp")': $(tail -n 2 "$h/out.txt" "$h/sig.txt" 2>/dev/null | tr '\n' ' ' | cut -c1-300)"
  fi
  rm -rf "$h"
}
case_gh_ok
case_gh_token
case_gh_complete
case_gh_pages
case_gh_fail partial "published $GZ" "GitHub already has a release 3 for $TAG (published, assets: $GZ) that is not a complete copy; nothing was deleted"
case_gh_fail upload_fail "deleted $GZ" "upload of $GZ.sha256 failed"
case_gh_fail tag_never none "GitHub does not have the forge's tag $TAG"
case_gh_fail forge_lsremote_fail none "exit status 128"
case_gh_fail download_mismatch "published $GZ,$GZ.sha256" "the ZIP downloaded from the public GitHub release differs from the built one"
# the draft request rejected (or applied with the reply lost): no id, the draft named; publish applied with the reply
# lost: not deleted (GitHub does not confirm a draft), named; the draft cannot be deleted: named; a draft of the tag
# already there (an earlier run): nothing deleted
case_gh_fail create_fail none "creating the draft release failed" "GitHub may hold a draft release for $TAG, check https://github.com/gh/r/releases by hand"
case_gh_fail patch_lost "published $GZ,$GZ.sha256" "publishing release 11 did not give draft false" "release 11 ($TAG) not deleted: GitHub did not confirm it is a draft, check https://github.com/gh/r/releases by hand"
case_gh_fail upload_delete_fail "draft $GZ" "upload of $GZ.sha256 failed" "deleting the draft release 11 ($TAG) on GitHub failed, check https://github.com/gh/r/releases by hand"
case_gh_fail existing_draft "draft " "GitHub already has a release 3 for $TAG (draft, assets: none) that is not a complete copy; nothing was deleted"
case_gh_retry
case_gh_hand_unknown
case_gh_signal create_slow
case_gh_signal upload_slow
case_release_signal push_main_slow ok
case_release_signal ok upload_slow
for s in INT TERM; do
  case_gh_signal_pg "$s" create_slow
  case_gh_signal_pg "$s" upload_slow
  case_release_signal_pg "$s" push_main_slow ok
  case_release_signal_pg "$s" ok upload_slow
done
case_release_signal_pg HUP ok upload_slow
for w in twice during; do
  case_hup_pg copy "$w"
  case_hup_pg release "$w"
done

# A CI cancel: forgejo-runner (host executor) sends SIGKILL to the step's process group, so no trap runs. KILL while the
# release's upload hangs (tag pushed, draft on the forge) or while the GitHub copy's draft request hangs (release
# published): the private token directories stay in TMPDIR; the next run removes them and stops at "tag exists" before
# any forge write
case_kill_pg() {
  local h m=$1 gm=$2 rc w0 w1 left; h=$(new_fixture) || exit 2
  release_pg_start "$h" "$m" "$gm"
  marker "$h" slow; kill -KILL -- "-$PG_PID"
  pg_wait "$PG_PID" 30
  left=$(ls -A "$h/tmp" | tr '\n' ' ')
  w0=$(grep -cE '^(POST|PATCH|DELETE|push) ' "$h/state/calls")
  rm -f "$h/state/slow"
  rc=$(run_release "$h" ok)
  w1=$(grep -cE '^(POST|PATCH|DELETE|push) ' "$h/state/calls")
  if [ -n "$left" ] && [ -z "$(ls -A "$h/tmp")" ] && [ "$rc" != 0 ] && grep -qF "tag $TAG exists" "$h/out.txt" && [ "$w0" = "$w1" ]; then
    ok "killed release ($m/$gm): the next run removes what it left in TMPDIR (${left% }) and stops at 'tag exists' with no forge write"
  else
    bad "killed release ($m/$gm): left '$left', after the rerun '$(ls -A "$h/tmp" | tr '\n' ' ')', rerun rc=$rc, writes $w0->$w1: $(tail -n 2 "$h/out.txt" | tr '\n' ' ' | cut -c1-200)"
  fi
  rm -rf "$h"
}
# the version's tag on the forge without a release (a run killed between the tag push and the draft request): the run
# stops at "tag exists" before any forge write
case_tag_only() {
  local h rc; h=$(new_fixture) || exit 2
  echo "$TAG $(cat "$h/state/remote-main") 0123456789abcdef0123456789abcdef01234567" >> "$h/state/remote-tags"
  rc=$(run_release "$h" ok)
  if [ "$rc" != 0 ] && grep -qF "tag $TAG exists" "$h/out.txt" && ! grep -qE '^(POST|PATCH|DELETE|push) ' "$h/state/calls" 2>/dev/null; then
    ok "tag only on the forge: rc=$rc, stops at 'tag exists' with no forge write"
  else
    bad "tag only on the forge: rc=$rc: $(tail -n 2 "$h/out.txt" | tr '\n' ' ' | cut -c1-200)"
  fi
  rm -rf "$h"
}
case_kill_pg upload_slow ok
case_kill_pg ok create_slow
case_tag_only

case_build_env
case_foreign_url
case_workflow
case_corrupt
[ "$FAILS" -eq 0 ]
