# tests/lib.sh alt_bwrap with a python3 that the caller's PATH finds outside /usr first (a shim directory as
# version managers install): the sandbox must still run the host's python3 from /usr.
. "$ALT_TESTS/lib.sh"
h=$(alt_scratch)
mkdir -p "$h/shim" "$h/work" "$h/src"
printf '#!/bin/sh\nexec /usr/bin/python3 "$@"\n' > "$h/shim/python3"
chmod 755 "$h/shim/python3"
out=$(PATH="$h/shim:$PATH" bash -c '. "$ALT_TESTS/lib.sh"; alt_bwrap "$1/root" "$1/src" "$1/work" python3 -I -c "print(\"sandbox python ok\")"' _ "$h" 2>&1)
if [ "$out" = "sandbox python ok" ]; then
  ok "alt_bwrap runs python3 from /usr when a shim directory comes first in PATH"
else
  bad "alt_bwrap with a python3 shim first in PATH: $(echo "$out" | head -n 3 | tr '\n' ' ')"
fi
rm -rf "$h"
[ "$FAILS" -eq 0 ]
