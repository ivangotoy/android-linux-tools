# Helpers for the shell tests (sourced). ALT_TREE = source tree under test, scratch below $TMPDIR.
set -u
# alt_bwrap links the host tools into a sandbox that mounts only /usr and /etc of the host: a tool found first in a
# directory outside /usr (e.g. a version-manager shim directory under HOME) would be a dangling link there
PATH=/usr/bin:$PATH
ALT_TOOLS="bash sh cat cp mv rm ln mkdir touch chmod ls basename dirname date tee sed grep awk cut sort uniq paste
  xargs find head tail tr wc sha256sum install tar gzip curl patch unzip zip python3 env true false sleep"
alt_scratch() {
  local d
  d=$(mktemp -d "$TMPDIR/alt-test.XXXXXX") || exit 2
  echo "$d"
}
# alt_bwrap ROOT SRC WORK CMD...: run CMD with SRC at /src (read-only) and WORK at /work, everything else of the
# host read-only (/usr, /etc); nothing outside WORK is writable
alt_bwrap() {
  local root=$1 src=$2 work=$3 l
  shift 3
  mkdir -p "$root/usr" "$root/etc" "$root/src" "$root/work" "$root/dev" "$root/proc" "$root/opt"
  for l in bin sbin lib lib64; do
    if [ -L "/$l" ]; then ln -sfn "$(readlink "/$l")" "$root/$l"; fi
  done
  # PATH: only the tools build.sh and package.sh use, as symlinks to the host's programs
  mkdir -p "$root/alt-path"
  for l in $ALT_TOOLS; do
    ln -sfn "$(command -v "$l")" "$root/alt-path/$l" || { echo "tests: missing host tool $l" >&2; exit 2; }
  done
  bwrap --bind "$root" / --ro-bind /usr /usr --ro-bind /etc /etc --ro-bind "$src" /src --bind "$work" /work \
    --dev /dev --proc /proc --clearenv --setenv PATH /alt-path --setenv TMPDIR /work/build/tmp --setenv JOBS 2 \
    --setenv HOME /work/build/home "$@"
}
# alt_drun NAME ARGS...: docker run --rm ARGS as container alt-test-<pid>-NAME, bounded: tini as PID 1 (--init), so
# the TERM of timeout ends the script (a shell that is PID 1 of the container ignores TERM, and the docker CLI then
# waits for ever), KILL 10 s later for a script that ignores TERM, and the container removed whatever happens (a
# killed docker CLI leaves it running). ALT_DRUN_TIMEOUT: seconds before the TERM (default 120).
alt_drun() {
  local name=alt-test-$$-$1 rc
  shift
  timeout -k 10 "${ALT_DRUN_TIMEOUT:-120}" docker run --rm --init --name "$name" "$@"
  rc=$?
  docker rm -f "$name" >/dev/null 2>&1
  return "$rc"
}
# ALT_IMAGE: the busybox ash container of the tests, the current Alpine release (refresh: docker pull digtvbg.com:6000/home/alpine:latest)
ALT_IMAGE=digtvbg.com:6000/home/alpine:latest
alt_need_image() {
  docker image inspect "$ALT_IMAGE" >/dev/null 2>&1 || { echo "tests: docker image $ALT_IMAGE missing (docker pull $ALT_IMAGE)" >&2; exit 2; }
}
FAILS=0
ok() { echo "ok   $*"; }
bad() { echo "FAIL $*"; FAILS=$((FAILS + 1)); }
