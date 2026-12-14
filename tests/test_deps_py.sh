# shellcheck shell=bash disable=SC1091
# ndk/scripts/deps.py (real script, copied into a tree of made-up recipes): rdeps prints the named recipes and every
# recipe that depends on one of them, directly or through another recipe; deps prints every recipe a name depends on;
# both one per line in ndk/build.sh's build order (ndk/recipes.list, dependencies first). DEPS lines quoted with "
# or ' or not at all; a recipe without DEPS. Usage errors and unknown recipes exit 2; -h prints the usage. On this
# tree: rdeps mbedtls is mbedtls, curl, git (curl links mbedtls, git links curl).
. "$ALT_TESTS/lib.sh"
h=$(alt_scratch) || exit 2
mkdir -p "$h/ndk/scripts" "$h/ndk/recipes"
cp "$ALT_TREE/ndk/scripts/deps.py" "$h/ndk/scripts/"
printf 'VERSION=1\n' > "$h/ndk/recipes/a.sh"
printf 'VERSION=1\nDEPS="a"\n' > "$h/ndk/recipes/b.sh"
printf "VERSION=1\nDEPS='b e'\n" > "$h/ndk/recipes/c.sh"
printf 'VERSION=1\nDEPS=a\n' > "$h/ndk/recipes/d.sh"
printf 'VERSION=1\n' > "$h/ndk/recipes/e.sh"
printf 'VERSION=1\nDEPS="c"\n' > "$h/ndk/recipes/f.sh"
printf '# build order\nd\nf c\n' > "$h/ndk/recipes.list"
# build order: a d (list: d), b e c f (list: f, with its dependencies first); c again is skipped
# run ARGS...: output (stdout and stderr) joined by spaces, then rc=N
run() { python3 -I "$h/ndk/scripts/deps.py" "$@" 2>&1 | tr '\n' ' '; echo "rc=${PIPESTATUS[0]}"; }
check() {
  local want=$1; shift
  if [ "$(run "$@")" = "$want" ]; then ok "deps.py $*: $want"; else bad "deps.py $*: got '$(run "$@")', want '$want'"; fi
}
check "a d b c f rc=0" rdeps a
check "b c f rc=0" rdeps b
check "e c f rc=0" rdeps e
check "b e c f rc=0" rdeps b e
check "f rc=0" rdeps f
check "a b e c rc=0" deps f
check "a rc=0" deps d
check "rc=0" deps a
check "deps.py: no recipe x usage: python3 -I ndk/scripts/deps.py rdeps|deps NAME... rc=2" rdeps a x
check "deps.py: need rdeps or deps and at least one recipe usage: python3 -I ndk/scripts/deps.py rdeps|deps NAME... rc=2" rdeps
check "deps.py: need rdeps or deps and at least one recipe usage: python3 -I ndk/scripts/deps.py rdeps|deps NAME... rc=2" list a
check "usage: python3 -I ndk/scripts/deps.py rdeps|deps NAME... rc=0" -h
# this tree
out=$(python3 -I "$ALT_TREE/ndk/scripts/deps.py" rdeps mbedtls 2>&1 | tr '\n' ' ')
if [ "$out" = "mbedtls curl git " ]; then ok "deps.py rdeps mbedtls on this tree: mbedtls curl git"; else bad "deps.py rdeps mbedtls on this tree: '$out'"; fi
rm -rf "$h"
[ "$FAILS" -eq 0 ]
