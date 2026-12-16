#!/usr/bin/env bash
# Builds and releases the module version set in ndk/build.conf (run by
# .forgejo/workflows/module-release.yml from a clone of main at the dispatched commit).
#
# Before dispatching: bump V2_VERSION/MODULE_RELEASE in ndk/build.conf and add the
# changelog bullet "- vX.Y-rN: ..." under "## History" in README.md and on top of CHANGELOG.md
# (update.json's changelog link).
#
# build (./build-ndk.sh, cache in ALT_BUILD_CACHE) -> check the ZIP -> release commit
# (README Contents/size lines and every per-command size cell from the built ZIP, root update.json =
# dist/update.json) and annotated tag, both
# local -> push the tag -> draft release on the tag -> upload ZIP + .sha256 -> download back
# and compare -> check the forge's tag and that main has not moved -> publish -> push main
# (fast-forward) last, so update.json on main names the new version only once its release is
# published. A failure before publish never moves main; it deletes the draft (once the forge
# confirms it is one) and then the pushed tag, so the same version can be run again; when the
# forge may hold a release for the tag (a lost reply), both are kept and named for a hand check.
# Last, ci/github-copy.sh copies the published release to the read-only GitHub mirror; a failed copy fails the job
# with the hand retry command but never touches the Forgejo release or main. After publish, any failure or stop
# (signal) ends with the hand steps left: the push of main and the copy, or the copy alone.
set -euo pipefail

: "${RELEASE_TOKEN:?}" "${GH_RELEASE_TOKEN:?}" "${SERVER_URL:?}" "${REPOSITORY:?}" "${ALT_BUILD_CACHE:?}"
# the tokens stay shell variables: no child gets them in its environment (./build-ndk.sh, docker, python3); curl
# reads them from private header files, git push gets the forge token for that one command (gitauth)
export -n RELEASE_TOKEN GH_RELEASE_TOKEN
MODID=android-linux-tools
API="$SERVER_URL/api/v1/repos/$REPOSITORY"
URL="$SERVER_URL/$REPOSITORY"
ORIGIN=$(sed -E 's|^([a-z]+://[^/]+).*|\1|' <<<"$SERVER_URL")
ROOT=$(git rev-parse --show-toplevel)
cd "$ROOT"
export GIT_AUTHOR_NAME="Ivan Angelov" GIT_AUTHOR_EMAIL="ivangotoy@gmail.com"
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME" GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"

log() { printf '==> %s\n' "$*" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
# every forge call: connected within 30 s, and failed when less than 1 byte/s moves for 120 s (a stalled forge
# would otherwise hold the job until the workflow timeout); no total cap, the ZIP upload and download are large
FCURL=(curl -sS --connect-timeout 30 --speed-limit 1 --speed-time 120)
# the same stall limit for git's HTTP transfers (ls-remote, push)
export GIT_HTTP_LOW_SPEED_LIMIT=1 GIT_HTTP_LOW_SPEED_TIME=120
# the token reaches curl in a header file in a private dir and git in the environment, never a command line.
# Only reads are retried: a retried POST/PATCH/DELETE can repeat a change the forge already made (a second draft
# release or asset) when only its reply was lost. Reads retry every error (--retry-all-errors), a connection reset
# included; a body captured from a failed attempt makes the JSON read after it fail, never pass.
api() {
    local m="$1" p="$2" retry=()
    shift 2
    if [ "$m" = GET ]; then retry=(--retry 3 --retry-all-errors); fi
    "${FCURL[@]}" --fail-with-body "${retry[@]}" -X "$m" -H "@$PRIV/auth" "$@" "$API$p"
}
code() { "${FCURL[@]}" --retry 3 --retry-all-errors -o /dev/null -w '%{http_code}' -H "@$PRIV/auth" "$API$1"; }
gitauth() { GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.extraHeader GIT_CONFIG_VALUE_0="Authorization: token $RELEASE_TOKEN" git "$@"; }
jget() { python3 -I -c 'import json,sys;d=json.load(sys.stdin)
for k in sys.argv[1].split("."): d=d[int(k)] if k.isdigit() else d[k]
print(d)' "$1"; }
conf() { sed -n "s/^$1=//p" ndk/build.conf; }
# on exit, after a failure before publish: delete the release only if the forge says it is still a draft (a
# publish whose reply was lost leaves a published release); then delete the pushed tag, but only when no release
# can be on it (no draft request was sent, or the draft is deleted). A failed tag push may still have reached the
# forge (a lost reply): the forge's tag is deleted only if it is this run's tag object, so a tag someone else
# pushed meanwhile stays. After publish: name the hand steps not done (push of main, GitHub copy). Always: remove the
# private dir and the downloaded-back assets; keeps the exit code
cleanup() {
    local rc=$? gone=1
    # a SIGHUP from now on (the terminal closed during cleanup) must not cut cleanup off: ignored, also by its children
    trap '' HUP
    set +e
    if [ "$PUBLISHED" != 1 ]; then
        [ "$DRAFT_SENT" = 1 ] && gone=0
        if [[ "$RELEASE_ID" =~ ^[0-9]+$ ]]; then
            if [ "$(api GET "/releases/$RELEASE_ID" 2>/dev/null | jget draft 2>/dev/null)" != True ]; then
                log "release $RELEASE_ID ($TAG) not deleted: the forge did not confirm it is a draft, check $URL/releases by hand"
            elif api DELETE "/releases/$RELEASE_ID" >/dev/null; then
                log "deleted draft release $RELEASE_ID ($TAG)"
                gone=1
            else
                log "deleting draft release $RELEASE_ID ($TAG) failed, check $URL/releases by hand"
            fi
        fi
        if [ "$TAG_PUSHED" = 1 ]; then
            if [ "$gone" != 1 ]; then
                log "tag $TAG kept on the forge: a release may be on it, check $URL/releases by hand"
            elif gitauth push -q origin ":refs/tags/$TAG"; then
                log "deleted tag $TAG on the forge; main was not moved"
            else
                log "deleting tag $TAG on the forge failed: delete it by hand before running $TAG again"
            fi
        elif [ "$TAG_SENT" = 1 ]; then
            if ! fl=$(git ls-remote --tags origin "refs/tags/$TAG" 2>/dev/null); then
                log "the push of tag $TAG failed and the forge could not be asked for the tag: check $URL/tags by hand"
            elif [ -z "$fl" ]; then
                :
            elif [ "${fl%%[[:space:]]*}" != "$(git rev-parse -q --verify "refs/tags/$TAG")" ]; then
                log "tag $TAG on the forge is not the tag this run made: not deleted"
            elif gitauth push -q origin ":refs/tags/$TAG"; then
                log "deleted tag $TAG on the forge (its push had failed); main was not moved"
            else
                log "deleting tag $TAG on the forge failed: delete it by hand before running $TAG again"
            fi
        fi
    else
        local hand="from this clone, with GH_RELEASE_TOKEN set in the environment: SERVER_URL=$SERVER_URL REPOSITORY=$REPOSITORY bash ci/github-copy.sh $TAG"
        if [ "$MAIN_PUSHED" != 1 ]; then
            log "release $TAG is published, but the push of main did not finish: if main on the forge is not $REL_SHA, update.json on main still names the previous version; push $REL_SHA to main by hand (if main moved, merge main of the forge into it first), then copy the release to the GitHub mirror $hand"
        elif [ "$COPIED" != 1 ]; then
            log "release $TAG is published on Forgejo and main is pushed, but the copy to the GitHub mirror failed or did not finish: retry it $hand"
        fi
    fi
    rm -rf "$PRIV" "$ROOT"/.work/back-*
    exit "$rc"
}
RELEASE_ID='' PUBLISHED=0 DRAFT_SENT=0 TAG_SENT=0 TAG_PUSHED=0 MAIN_PUSHED=0 COPIED=0
# the token header files: a private directory in TMPDIR, outside the clone (./build-ndk.sh mounts the clone into the
# builder, so every upstream build script could read them there). A CI cancel kills the job's process group with
# SIGKILL (forgejo-runner, host executor) and no trap runs: what a killed run left (also the GitHub copy's), the next
# run removes here.
rm -rf "${TMPDIR:-/tmp}"/alt-release-priv.* "${TMPDIR:-/tmp}"/alt-ghcopy-priv.*
PRIV=$(mktemp -d "${TMPDIR:-/tmp}/alt-release-priv.XXXXXX")
trap cleanup EXIT
# SIGHUP (the terminal of a hand run closed): a trap, so the shell exits through cleanup. Without one, a command
# substitution that runs a pipeline answers the SIGHUP by sending SIGHUP to the whole process group (the shell has no
# job control), and that second SIGHUP kills the shell before or while cleanup runs. cleanup ignores HUP.
trap 'trap "" HUP; exit 129' HUP
(umask 077 && printf 'Authorization: token %s\n' "$RELEASE_TOKEN" > "$PRIV/auth" &&
    printf 'Authorization: Bearer %s\n' "$GH_RELEASE_TOKEN" > "$PRIV/ghauth")

V2=$(conf V2_VERSION); REL=$(conf MODULE_RELEASE)
[[ "$REL" =~ ^[0-9]+$ ]] || die "bad MODULE_RELEASE '$REL'"
[[ "$V2" =~ ^([0-9]+)\.([0-9]+)$ ]] || die "bad V2_VERSION '$V2'"
VCODE=$((BASH_REMATCH[1] * 100000 + BASH_REMATCH[2] * 1000 + 10#$REL))
TAG="v$V2-r$REL"
ZIP="$MODID-$TAG.zip"
UPDATE_URL="$URL/raw/branch/main/update.json"

# fail early: the version must be new and have its changelog bullet
git ls-remote --exit-code --tags origin "refs/tags/$TAG" >/dev/null 2>&1 && die "tag $TAG exists: bump MODULE_RELEASE or V2_VERSION"
[ "$(code "/tags/$TAG")" = 404 ] || die "tag $TAG exists (or the check failed)"
[ "$(code "/releases/tags/$TAG")" = 404 ] || die "release $TAG exists (or the check failed)"
# the dots of TAG escaped: as a regex they match any character, and the release text below takes the bullet of TAG itself
grep -q "^- ${TAG//./\\.}: " README.md || die "README.md has no changelog bullet '- $TAG: ...'"
# update.json links CHANGELOG.md as the changelog: its newest (first) bullet must be this release's
CL_FIRST=$(grep -m1 '^- v' CHANGELOG.md 2>/dev/null) || true
[[ "$CL_FIRST" == "- $TAG: "* ]] || die "CHANGELOG.md does not start with the bullet '- $TAG: ...'"
log "release $TAG (versionCode $VCODE)"

# build with the persistent cache (downloads, per-recipe builds, outputs)
mkdir -p "$ALT_BUILD_CACHE" .work
ln -sfn "$ALT_BUILD_CACHE" .work/ndk
./build-ndk.sh

# check the module
[ -f "dist/$ZIP" ] && [ -f "dist/$ZIP.sha256" ] || die "dist/$ZIP or its .sha256 missing"
(cd dist && sha256sum -c --quiet "$ZIP.sha256") || die "dist/$ZIP.sha256 does not verify"
unzip -tq "dist/$ZIP" >/dev/null || die "zip test failed"
PROP=$(unzip -p "dist/$ZIP" module.prop)
for want in "version=$TAG" "versionCode=$VCODE" "updateJson=$UPDATE_URL"; do
    grep -qxF "$want" <<<"$PROP" || die "module.prop lacks '$want'"
done
python3 -I - "dist/update.json" "dist/MANIFEST-v2.json" "$TAG" "$VCODE" "$URL/releases/download/$TAG/$ZIP" <<'PY' || die "dist/update.json or MANIFEST does not match"
import json, sys
u, m = json.load(open(sys.argv[1])), json.load(open(sys.argv[2]))
assert u["version"] == sys.argv[3] and u["versionCode"] == int(sys.argv[4]) and u["zipUrl"] == sys.argv[5], u
assert m["version"] == sys.argv[3] and m["versionCode"] == int(sys.argv[4]) and m["host_check_errors"] == 0, m
PY
ZIP_SHA=$(sha256sum "dist/$ZIP" | cut -d' ' -f1)
log "built $ZIP sha256 $ZIP_SHA"

# release commit: README Contents/size lines (with every per-command libexec size cell: floor(bytes/1024) of the
# program the built ZIP packs for that command), root update.json
python3 -I - README.md dist/MANIFEST-v2.json "$TAG" "$ZIP" "dist/$ZIP" <<'PY' || die "README size lines do not match the built module"
import json, re, sys, zipfile
path, man, tag, zipn, zipp = sys.argv[1:]
m = json.load(open(man))
s = open(path).read()
lx = "system/etc/android-linux-tools/libexec/"
packed = {i.filename[len(lx):]: i.file_size for i in zipfile.ZipFile(zipp).infolist()
          if i.filename.startswith(lx) and not i.is_dir()}
# a linked name (tools[].link) is not in the ZIP: its size is that of the program it is a hardlink of
prog = {t["tool"]: t.get("link", t["libexec"]) for t in m["tools"] if t["tool"]}
seen = set()
def cell(mo):
    cmd = mo.group(2)
    if cmd not in prog or prog[cmd] not in packed:
        sys.exit(f"README: row of {cmd}: no program of that command in {zipn}")
    seen.add(cmd)
    return f"{mo.group(1)}{packed[prog[cmd]] // 1024}{mo.group(4)}"
s = re.sub(r"^(\| `([^`]+)` \| [^|]+ \| [^|]+ \| [^|]+ \| )([0-9]+)((?: \(=[^)|]*\))? \| [^|]* \|)$", cell, s, flags=re.M)
if seen != set(prog):
    sys.exit("README: no size row for " + " ".join(sorted(set(prog) - seen)))
for pat, rep in ((r"^## Contents \(v[0-9.]+-r[0-9]+\)$", f"## Contents ({tag})"),
                 (r"`dist/MANIFEST-v2\.json` of the v[0-9.]+-r[0-9]+ build\.", f"`dist/MANIFEST-v2.json` of the {tag} build."),
                 (r"^\| `android-linux-tools-v[0-9.]+-r[0-9]+\.zip` \| [0-9]+ \| [0-9.]+ MB \|$",
                  f"| `{zipn}` | {m['zip_bytes']} | {m['unpacked_mb']} MB |")):
    s, k = re.subn(pat, rep, s, count=1, flags=re.M)
    if k != 1:
        sys.exit(f"README: no line matching {pat}")
open(path, "w").write(s)
PY
cp dist/update.json update.json
git add README.md update.json
git commit -q -m "Release $TAG"
git tag -a "$TAG" -m "$TAG"
REL_SHA=$(git rev-parse HEAD)
BASE_MAIN=$(git rev-parse HEAD^)
log "release commit $REL_SHA, tag $TAG (local)"

# release text and request, before anything is pushed
# the ZIP's sha256 (from the .sha256 asset, checked against the ZIP above) is in the text, a second copy to check a
# download against
BODY=$(python3 -I - README.md "$TAG" "$ZIP" dist/MANIFEST-v2.json "dist/$ZIP.sha256" <<'PY'
import json, re, sys
path, tag, zipn, man, shaf = sys.argv[1:]
sha = open(shaf).read().split()[0]
if not re.fullmatch(r"[0-9a-f]{64}", sha):
    sys.exit(f"{shaf}: no sha256")
s = open(path).read()
cmds = re.search(r"^(\d+) commands plus `alt-list`", s, re.M).group(1)
b = re.search(r"^- " + re.escape(tag) + r": (.*?)(?=^- |^## |\Z)", s, re.M | re.S).group(1)
change = " ".join(l.strip() for l in b.strip().splitlines())
change = change[0].upper() + change[1:]
size = json.load(open(man))["zip_bytes"]
print(f"Android Linux tools {tag}: one module ZIP with {cmds} Linux command-line tools for rooted Android "
      "(aarch64), built with the Android NDK. Install it from the root manager app (Magisk, KernelSU with or "
      "without a metamodule, APatch) and reboot.\n\n"
      f"Changes:\n- {change}\n\n"
      f"Assets: `{zipn}` ({size} bytes) and its `.sha256`.\n"
      f"SHA-256 of `{zipn}`: `{sha}`")
PY
)
REQ=$(python3 -I -c 'import json,sys;print(json.dumps({"tag_name":sys.argv[1],"name":sys.argv[1],"body":sys.argv[2],"draft":True}))' "$TAG" "$BODY")

# push the tag (and its commit); main stays where it is until the release is published
TAG_SENT=1
gitauth push -q origin "refs/tags/$TAG" || die "push of tag $TAG failed"
TAG_PUSHED=1

# draft release on the tag, upload, download back
# a rejected request, or one the forge applied but whose reply was lost, may leave a draft on the forge
nodraft="creating the draft release failed: the forge may hold a draft release for tag $TAG, check $URL/releases by hand"
DRAFT_SENT=1
RELEASE_ID=$(api POST /releases -H 'Content-Type: application/json' -d "$REQ" | jget id) || die "$nodraft"
[[ "$RELEASE_ID" =~ ^[0-9]+$ ]] || die "$nodraft (reply id '$RELEASE_ID')"
log "draft release $RELEASE_ID"
for f in "$ZIP" "$ZIP.sha256"; do
    id=$(api POST "/releases/$RELEASE_ID/assets?name=$f" -F "attachment=@dist/$f" | jget id)
    u=$(api GET "/releases/$RELEASE_ID/assets/$id" | jget browser_download_url)
    # the token header goes only to this forge (scheme and host of SERVER_URL), not to a host the reply names
    [[ "$u" == "$ORIGIN"/* ]] || die "download URL of $f is not on $ORIGIN: $u"
    "${FCURL[@]}" -L --fail-with-body --retry 3 --retry-all-errors -H "@$PRIV/auth" -o ".work/back-$f" "$u"
    cmp -s "dist/$f" ".work/back-$f" || die "uploaded $f differs from dist/$f"
    rm -f ".work/back-$f"
    log "uploaded and compared $f"
done

# before publishing: the forge's tag is the release commit, and main is still the commit the release commit was
# made on (so the push of main below is a fast-forward)
[ "$(api GET "/tags/$TAG" | jget commit.sha)" = "$REL_SHA" ] || die "tag $TAG on the forge does not point at $REL_SHA"
[ "$(git ls-remote origin refs/heads/main | cut -f1)" = "$BASE_MAIN" ] || die "main on the forge moved since $BASE_MAIN: not publishing $TAG"

# publish, then push main with update.json naming the new version
api PATCH "/releases/$RELEASE_ID" -H 'Content-Type: application/json' -d '{"draft":false}' >/dev/null
PUBLISHED=1
log "published $TAG"
# a push that lands on main after the check above (while publishing) makes this push a non-fast-forward: fetch
# main, merge it into the release commit and push again (at most 3 pushes), so the tag stays an ancestor of main and
# update.json names this release; a failed fetch or a conflicting merge stops with the hand step of cleanup
n=1
until gitauth push -q origin "HEAD:refs/heads/main"; do
    [ "$n" -lt 3 ] || die "push of main failed"
    n=$((n + 1))
    gitauth fetch -q origin refs/heads/main || die "push of main failed, and fetching main from the forge failed"
    if git merge-base --is-ancestor "$REL_SHA" FETCH_HEAD; then
        log "main on the forge already contains $REL_SHA"
        break
    fi
    log "main on the forge moved to $(git rev-parse FETCH_HEAD) while publishing: merging it"
    git merge -q --no-edit FETCH_HEAD || { git merge --abort; die "push of main failed: main on the forge moved and does not merge with $REL_SHA"; }
done
MAIN_PUSHED=1
log "pushed main $(git rev-parse HEAD)"
log "done: $UPDATE_URL -> $TAG"

# copy to the GitHub mirror: only now, so a GitHub failure can never hold back or undo the Forgejo release; the
# child gets the paths of the private header and body files, not the token
printf '%s\n' "$BODY" > "$PRIV/ghbody"
GH_AUTH_FILE="$PRIV/ghauth" GH_BODY_FILE="$PRIV/ghbody" bash ci/github-copy.sh "$TAG" ||
    die "the copy to the GitHub mirror failed (see above)"
COPIED=1
log "copied $TAG to the GitHub mirror"
