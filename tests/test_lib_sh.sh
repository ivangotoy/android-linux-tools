# tests/lib.sh alt_bwrap with a python3 that the caller's PATH finds outside /usr first (a shim directory as
# version managers install): the sandbox must still run the host's python3 from /usr.
. "$ALT_TESTS/lib.sh"
h=$(alt_scratch) || exit 2
mkdir -p "$h/shim" "$h/work" "$h/src"
printf '#!/bin/sh\nexec /usr/bin/python3 "$@"\n' > "$h/shim/python3"
chmod 755 "$h/shim/python3"
out=$(PATH="$h/shim:$PATH" bash -c '. "$ALT_TESTS/lib.sh"; alt_bwrap "$1/root" "$1/src" "$1/work" python3 -I -c "print(\"sandbox python ok\")"' _ "$h" 2>&1)
if [ "$out" = "sandbox python ok" ]; then
  ok "alt_bwrap runs python3 from /usr when a shim directory comes first in PATH"
else
  bad "alt_bwrap with a python3 shim first in PATH: $(echo "$out" | head -n 3 | tr '\n' ' ')"
fi
# alt_scratch: a failed mktemp exits only the $(...) subshell, so every caller must stop on its status
# (h='' would turn "$h/work" into /work); checked once by behaviour (mktemp in a missing TMPDIR) and once over every caller
out=$(TMPDIR="$h/missing" bash -c '. "$ALT_TESTS/lib.sh"; d=$(alt_scratch); echo "rc=$? d=[$d]"' 2>/dev/null)
# the wrappers that print alt_scratch's dir (new_tree, new_fixture) have the same gap at their own callers
unchecked=$(grep -n -E 'h=\$\((alt_scratch|new_tree|new_fixture)\)' "$ALT_TESTS"/test_*.sh |
            grep -v -E 'h=\$\((alt_scratch|new_tree|new_fixture)\) \|\| exit' | sed "s|^$ALT_TESTS/||")
if [ "$out" = "rc=2 d=[]" ] && [ -z "$unchecked" ]; then
  ok "alt_scratch: a failed mktemp gives status 2 and every caller (also of new_tree, new_fixture) stops on it"
else
  bad "alt_scratch with a failing mktemp: $out; callers that go on with an empty path: $(echo "$unchecked" | tr '\n' ' ')"
fi
# alt_drun: a container whose script ignores TERM still ends (TERM after ALT_DRUN_TIMEOUT, KILL 10 s later: status
# 137) and is removed. Every docker
# run of the tests goes through alt_drun.
command -v docker >/dev/null || { echo "tests: missing host tool docker" >&2; exit 2; }
docker image inspect alpine:3.22 >/dev/null 2>&1 || { echo "tests: docker image alpine:3.22 missing" >&2; exit 2; }
start=$SECONDS
ALT_DRUN_TIMEOUT=2 alt_drun ignore-term --network none alpine:3.22 sh -c 'trap "" TERM; while :; do sleep 1; done' >/dev/null 2>&1
rc=$? took=$((SECONDS - start))
left=$(docker ps -aq --filter "name=^alt-test-$$-ignore-term$")
if [ "$rc" -eq 137 ] && [ "$took" -ge 2 ] && [ "$took" -lt 60 ] && [ -z "$left" ]; then
  ok "alt_drun ends a container that ignores TERM and removes it"
else
  bad "alt_drun with a TERM-ignoring container: rc=$rc after ${took}s, left=${left:-none}"
  [ -n "$left" ] && docker rm -f "$left" >/dev/null 2>&1
fi
raw=$(grep -n 'docker run' "$ALT_TESTS"/*.sh | grep -v "^$ALT_TESTS/lib.sh:" | grep -v "^$ALT_TESTS/test_lib_sh.sh:")
if [ -z "$raw" ]; then
  ok "every docker run of the tests goes through alt_drun"
else
  bad "docker run outside alt_drun: $raw"
fi
rm -rf "$h"
[ "$FAILS" -eq 0 ]
