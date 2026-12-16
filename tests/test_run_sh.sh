# shellcheck shell=bash disable=SC1091
# tests/run.sh NAME...: a copy of run.sh next to two made-up test files runs only the files named (by file name or
# by the name without test_ and the extension), with or without TREE first; an unknown NAME stops it with status 2;
# without NAMEs every file runs.
. "$ALT_TESTS/lib.sh"
h=$(alt_scratch) || exit 2
mkdir -p "$h/t"
cp "$ALT_TESTS/run.sh" "$h/t/run.sh"
printf 'echo "ran a"\n' > "$h/t/test_a.sh"
printf 'echo "ran bb"\n' > "$h/t/test_bb.sh"
# r ARGS...: run the copy; prints its output and rc=<status>
r() { (bash "$h/t/run.sh" "$@" 2>&1; echo "rc=$?"); }
out=$(r "$ALT_TREE" bb)
case "$out" in
  *"ran a"*) bad "run.sh TREE bb: also ran test_a.sh" ;;
  *"ran bb"*rc=0) ok "run.sh TREE NAME: only the named file runs" ;;
  *) bad "run.sh TREE bb: $(echo "$out" | tr '\n' ' ')" ;;
esac
out=$(cd "$h" && r test_a.sh)
case "$out" in
  *"ran bb"*) bad "run.sh test_a.sh: also ran test_bb.sh" ;;
  *"ran a"*rc=0) ok "run.sh NAME without TREE: the file name selects" ;;
  *) bad "run.sh test_a.sh: $(echo "$out" | tr '\n' ' ')" ;;
esac
out=$(r "$ALT_TREE" nope)
case "$out" in
  *"ran "*) bad "run.sh nope: ran a test file" ;;
  *"no test file nope"*rc=2) ok "run.sh: an unknown NAME stops with status 2" ;;
  *) bad "run.sh nope: $(echo "$out" | tr '\n' ' ')" ;;
esac
out=$(r "$ALT_TREE")
case "$out" in
  *"ran a"*"ran bb"*rc=0) ok "run.sh without NAMEs: every file runs" ;;
  *) bad "run.sh TREE: $(echo "$out" | tr '\n' ' ')" ;;
esac
rm -rf "$h"
[ "$FAILS" -eq 0 ]
