#!/usr/bin/env bash
# Copies the published Forgejo release TAG to the read-only GitHub mirror (same tag, title, body, ZIP and .sha256).
#   ci/github-copy.sh TAG
# Run by ci/module-release.sh after the Forgejo release is published and main is pushed; can be run by hand with
# the same environment (from a clone whose origin is the forge, with dist/ of the release build) to retry a copy.
# Env: GH_RELEASE_TOKEN (GitHub token, repo scope) or GH_AUTH_FILE (a private file holding its Authorization
# header line, copied at the start), SERVER_URL and REPOSITORY (the forge), GH_REPO (default ivangotoy/android-linux-tools),
# GH_BODY_FILE (release text; default: the body of the Forgejo release, read anonymously), GH_ASSET_DIR (default
# dist), GH_TAG_WAIT and GH_TAG_POLL (seconds to wait for the mirror to deliver the tag, and between looks;
# default 900 and 30).
# Never creates or moves a ref on GitHub: the push mirror delivers the tag, this script waits until GitHub has the
# forge's tag object. A release for TAG that already holds both assets with the built ZIP is left as it is; any
# other existing release for TAG stops the copy, nothing is deleted. A draft this run made is deleted when the copy
# fails or is stopped (signal) before it is published. The token goes only to api.github.com and uploads.github.com, in a header file;
# downloads (the public release URL) are anonymous.
set -euo pipefail
# the token stays a shell variable: no child gets it in its environment (mktemp, git, python3); curl reads it from
# a private header file
if [ -n "${GH_RELEASE_TOKEN:-}" ]; then export -n GH_RELEASE_TOKEN; fi

TAG=${1:?usage: github-copy.sh TAG}
: "${SERVER_URL:?}" "${REPOSITORY:?}"
GH_REPO=${GH_REPO:-ivangotoy/android-linux-tools}
GH_ASSET_DIR=${GH_ASSET_DIR:-dist}
GH_TAG_WAIT=${GH_TAG_WAIT:-900}
GH_TAG_POLL=${GH_TAG_POLL:-30}
GHAPI=https://api.github.com/repos/$GH_REPO
GHUP=https://uploads.github.com/repos/$GH_REPO
ZIP="android-linux-tools-$TAG.zip"
export GIT_HTTP_LOW_SPEED_LIMIT=1 GIT_HTTP_LOW_SPEED_TIME=120

log() { printf '==> github: %s\n' "$*" >&2; }
# every failure ends with this message (fail, or any other non-zero exit through the EXIT trap); it says nothing about
# the Forgejo release or main: a hand run can fail before either is known (module-release.sh reports both)
FAILED=0
fail() {
    FAILED=1
    printf 'ERROR: GitHub copy of release %s failed: %s; retry by hand from the release clone, with GH_RELEASE_TOKEN set in the environment: SERVER_URL=%s REPOSITORY=%s bash ci/github-copy.sh %s\n' \
        "$TAG" "$*" "$SERVER_URL" "$REPOSITORY" "$TAG" >&2
    exit 1
}
# the same connect timeout and stall limit as the forge calls of module-release.sh; only reads are retried
FCURL=(curl -sS --connect-timeout 30 --speed-limit 1 --speed-time 120)
GHH=(-H 'Accept: application/vnd.github+json' -H 'X-GitHub-Api-Version: 2022-11-28')
jget() { python3 -I -c 'import json,sys;d=json.load(sys.stdin)
for k in sys.argv[1].split("."): d=d[int(k)] if k.isdigit() else d[k]
print(d)' "$1"; }

# the token header file: a private directory in TMPDIR with a fixed prefix; what a killed run left (SIGKILL, no trap:
# see ci/module-release.sh), the next run removes
rm -rf "${TMPDIR:-/tmp}"/alt-ghcopy-priv.*
PRIV=$(mktemp -d "${TMPDIR:-/tmp}/alt-ghcopy-priv.XXXXXX")
RID='' CREATED=0 PUBLISHED=0 DONE=0
# on exit: a run that did not reach its end (DONE) is a failure, also when a signal stopped it (the trap then sees
# $? = 0); a draft this run asked for and did not publish is deleted once GitHub confirms it is a draft, or named for
# a check by hand when no release id came back
cleanup() {
    local rc=$?
    # a SIGHUP from now on (the terminal closed during cleanup) must not cut cleanup off: ignored, also by its children
    trap '' HUP
    set +e
    if [ "$DONE" != 1 ] && [ "$FAILED" != 1 ]; then
        FAILED=1
        if [ "$rc" = 0 ]; then (fail "stopped before the end (signal)"); else (fail "exit status $rc"); fi
    fi
    [ "$DONE" = 1 ] || [ "$rc" != 0 ] || rc=1
    if [ "$CREATED" = 1 ] && [ "$PUBLISHED" != 1 ] && ! [[ "$RID" =~ ^[0-9]+$ ]]; then
        log "the draft request for $TAG got no release id back: GitHub may hold a draft release for $TAG, check https://github.com/$GH_REPO/releases by hand"
    elif [ "$CREATED" = 1 ] && [ "$PUBLISHED" != 1 ]; then
        if [ "$(gh GET "$GHAPI/releases/$RID" 2>/dev/null | jget draft 2>/dev/null)" != True ]; then
            log "release $RID ($TAG) not deleted: GitHub did not confirm it is a draft, check https://github.com/$GH_REPO/releases by hand"
        elif gh DELETE "$GHAPI/releases/$RID" >/dev/null; then
            log "deleted the draft release $RID ($TAG) on GitHub"
        else
            log "deleting the draft release $RID ($TAG) on GitHub failed, check https://github.com/$GH_REPO/releases by hand"
        fi
    fi
    rm -rf "$PRIV"
    exit "$rc"
}
trap cleanup EXIT
# SIGHUP (the terminal of a hand run closed): a trap, so the shell exits through cleanup. Without one, a command
# substitution that runs a pipeline answers the SIGHUP by sending SIGHUP to the whole process group (the shell has no
# job control), and that second SIGHUP kills the shell before or while cleanup runs. cleanup ignores HUP.
trap 'trap "" HUP; exit 129' HUP
# the header file is this run's own copy: the caller may remove its file while the copy still runs (module-release.sh
# stopped by a signal removes its private dir), and cleanup still needs it to delete a draft
if [ -n "${GH_RELEASE_TOKEN:-}" ]; then
    (umask 077 && printf 'Authorization: Bearer %s\n' "$GH_RELEASE_TOKEN" > "$PRIV/auth")
else
    (umask 077 && cat "${GH_AUTH_FILE:?GH_RELEASE_TOKEN or GH_AUTH_FILE must be set}" > "$PRIV/auth")
fi
AUTH=$PRIV/auth
# gh METHOD URL [curl args]: an authenticated GitHub API call; the URL must be on api.github.com or uploads.github.com
gh() {
    local m=$1 u=$2 retry=()
    shift 2
    case "$u" in https://api.github.com/*|https://uploads.github.com/*) ;; *) fail "refusing to send the token to $u" ;; esac
    if [ "$m" = GET ]; then retry=(--retry 3 --retry-all-errors); fi
    "${FCURL[@]}" --fail-with-body "${retry[@]}" -X "$m" -H "@$AUTH" "${GHH[@]}" "$@" "$u"
}

# the built assets
[ -f "$GH_ASSET_DIR/$ZIP" ] && [ -f "$GH_ASSET_DIR/$ZIP.sha256" ] || fail "$GH_ASSET_DIR/$ZIP or its .sha256 missing"
(cd "$GH_ASSET_DIR" && sha256sum -c --quiet "$ZIP.sha256") || fail "$GH_ASSET_DIR/$ZIP.sha256 does not verify"
ZIP_SHA=$(sha256sum "$GH_ASSET_DIR/$ZIP" | cut -d' ' -f1)

# release text: given by module-release.sh, else the body of the published Forgejo release (anonymous read)
if [ -n "${GH_BODY_FILE:-}" ]; then
    BODY=$(cat "$GH_BODY_FILE")
else
    FREL=$("${FCURL[@]}" --fail-with-body --retry 3 --retry-all-errors "$SERVER_URL/api/v1/repos/$REPOSITORY/releases/tags/$TAG") ||
        fail "cannot read the Forgejo release $TAG"
    [ "$(jget draft <<<"$FREL")" = False ] || fail "the Forgejo release $TAG is not published"
    BODY=$(jget body <<<"$FREL")
fi

# wait until the push mirror has delivered the forge's tag object to GitHub
FOBJ=$(git ls-remote --tags origin "refs/tags/$TAG" | cut -f1)
[ -n "$FOBJ" ] || fail "the forge has no tag $TAG"
end=$(( $(date +%s) + GH_TAG_WAIT ))
while :; do
    GOBJ=$(git ls-remote --tags "https://github.com/$GH_REPO" "refs/tags/$TAG" 2>/dev/null | cut -f1) || GOBJ=
    [ "$GOBJ" = "$FOBJ" ] && break
    [ "$(date +%s)" -lt "$end" ] || fail "GitHub does not have the forge's tag $TAG ($FOBJ) after ${GH_TAG_WAIT}s (push mirror)"
    sleep "$GH_TAG_POLL"
done
log "tag $TAG on GitHub is the forge's ($FOBJ)"

# back: download ZIP from the public release URL (anonymous, redirects followed) and compare its sha256
back() {
    "${FCURL[@]}" -L --fail-with-body --retry 3 --retry-all-errors -o "$PRIV/back.zip" "https://github.com/$GH_REPO/releases/download/$TAG/$ZIP" &&
        [ "$(sha256sum "$PRIV/back.zip" | cut -d' ' -f1)" = "$ZIP_SHA" ]
}

# an existing release for TAG (drafts included: only the list shows them): every page of the list (100 releases per
# page) until TAG's release or a page that is not full; a page that cannot be read stops the copy
EXIST='' page=1
while :; do
    LIST=$(gh GET "$GHAPI/releases?per_page=100&page=$page") || fail "cannot list the GitHub releases (page $page)"
    EXIST=$(python3 -I -c 'import json,sys
t=sys.argv[1]
l=json.load(sys.stdin)
r=[x for x in l if x.get("tag_name")==t]
if r:
    x=r[0]; n=sorted(a["name"] for a in x.get("assets",[]))
    print("%s %s %s" % (x["id"], "draft" if x.get("draft") else "published", ",".join(n)))
elif len(l) >= 100:
    print("next")' "$TAG" <<<"$LIST") || fail "cannot read the GitHub release list (page $page)"
    [ "$EXIST" = next ] || break
    page=$((page + 1))
done
if [ -n "$EXIST" ]; then
    read -r eid estate enames <<<"$EXIST"
    if [ "$estate" = published ] && [ "$enames" = "$ZIP,$ZIP.sha256" ] && back; then
        log "release $TAG on GitHub already holds $ZIP (sha256 $ZIP_SHA) and its .sha256: nothing to do"
        DONE=1
        exit 0
    fi
    fail "GitHub already has a release $eid for $TAG ($estate, assets: ${enames:-none}) that is not a complete copy; nothing was deleted, check https://github.com/$GH_REPO/releases by hand"
fi

# draft, upload, publish, download back
REQ=$(python3 -I -c 'import json,sys;print(json.dumps({"tag_name":sys.argv[1],"name":sys.argv[1],"body":sys.argv[2],"draft":True}))' "$TAG" "$BODY")
CREATED=1
RID=$(gh POST "$GHAPI/releases" -H 'Content-Type: application/json' -d "$REQ" | jget id) ||
    fail "creating the draft release failed"
[[ "$RID" =~ ^[0-9]+$ ]] || fail "creating the draft release gave no id ('$RID')"
log "draft release $RID"
for f in "$ZIP" "$ZIP.sha256"; do
    size=$(gh POST "$GHUP/releases/$RID/assets?name=$f" -H 'Content-Type: application/octet-stream' \
        --data-binary "@$GH_ASSET_DIR/$f" | jget size) || fail "upload of $f failed"
    [ "$size" = "$(stat -c %s "$GH_ASSET_DIR/$f")" ] || fail "GitHub reports $size bytes for $f, the file has $(stat -c %s "$GH_ASSET_DIR/$f")"
    log "uploaded $f ($size bytes)"
done
[ "$(gh PATCH "$GHAPI/releases/$RID" -H 'Content-Type: application/json' -d '{"draft":false}' | jget draft)" = False ] ||
    fail "publishing release $RID did not give draft false"
PUBLISHED=1
log "published $TAG on GitHub"
back || fail "the ZIP downloaded from the public GitHub release differs from the built one (sha256 $ZIP_SHA); the GitHub release is published and was not changed"
log "done: https://github.com/$GH_REPO/releases/tag/$TAG holds $ZIP (sha256 $ZIP_SHA)"
DONE=1
