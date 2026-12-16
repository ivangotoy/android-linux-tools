#!/usr/bin/env bash
# Regression tests of the build, packaging and release scripts (host only; nothing here ships in the module).
#   tests/run.sh [TREE] [NAME...]   run tests/test_* against the source tree TREE (default: this checkout); a first
#   argument that is a directory is TREE. With NAMEs, only those files run: NAME is the file name (test_stage_py.sh)
#   or that name without test_ and the extension (stage_py); a NAME that matches no file stops with status 2.
# Needs bwrap, python3, curl, zip, unzip, vim and docker (digtvbg.com:6000/home/alpine:latest image). Scratch goes to $TMPDIR (never /tmp).
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
tree=$here/..
if [ "$#" -gt 0 ] && [ -d "$1" ]; then tree=$1; shift; fi
tree=$(cd "$tree" && pwd) || exit 2
sel=()
for n in "$@"; do
  m=
  for t in "$here"/test_*; do
    b=${t##*/}; s=${b#test_}
    if [ "$n" = "$b" ] || [ "$n" = "${s%.*}" ]; then m=$t; fi
  done
  [ -n "$m" ] || { echo "tests: no test file $n" >&2; exit 2; }
  sel+=("$m")
done
[ "${#sel[@]}" -gt 0 ] || sel=("$here"/test_*)
for t in bwrap python3 curl zip unzip vim docker; do
  command -v "$t" >/dev/null || { echo "tests: missing host tool $t" >&2; exit 2; }
done
case "${TMPDIR:-}" in
  ''|/tmp|/tmp/*) echo "tests: set TMPDIR to a disk-backed directory (not /tmp)" >&2; exit 2 ;;
esac
export ALT_TREE=$tree ALT_TESTS=$here
fail=0
for t in "${sel[@]}"; do
  echo "== $(basename "$t") (tree $tree)"
  case "$t" in
    *.py) python3 -I "$t" ;;
    *.sh) bash "$t" ;;
  esac
  rc=$?
  [ "$rc" -eq 0 ] || { echo "FAILED $(basename "$t") rc=$rc"; fail=1; }
done
[ "$fail" -eq 0 ] && echo "tests: all passed" || echo "tests: FAILURES"
exit "$fail"
