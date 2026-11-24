# Recipe build() functions (ndk/recipes/*.sh) run under `bash -eo pipefail` (ndk/build.sh): a check in them must
# stop the build when it fails.
. "$ALT_TESTS/lib.sh"
# bash -e ignores the status of a negated command (`! grep ...`) and of every command of an && list but the last
# (`[ A ] && [ B ]` goes on when A fails): no recipe may use either as a check statement
hits=$(grep -n -E '^[[:space:]]*! |^[[:space:]]*\[[^|]*\][[:space:]]*&&[[:space:]]*\[[^|]*\][[:space:]]*$' "$ALT_TREE"/ndk/recipes/*.sh |
       sed "s|^$ALT_TREE/||")
if [ -z "$hits" ]; then
  ok "recipes: no check written as a negated command or an && list (bash -e ignores both)"
else
  bad "recipes: checks that bash -e ignores: $(echo "$hits" | tr '\n' ' ')"
fi
[ "$FAILS" -eq 0 ]
