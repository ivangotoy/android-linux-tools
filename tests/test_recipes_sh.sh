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

# every patch says where it comes from (README: each header cites its source): a `Source:` line before the diff
nosrc=$(for p in "$ALT_TREE"/ndk/patches/*/*.patch; do
          sed -n '/^--- /q;/^diff /q;p' "$p" | grep -q '^Source:' || echo "${p#"$ALT_TREE"/}"
        done)
if [ -z "$nosrc" ]; then ok "patches: every header has a Source: line"; else bad "patches without a Source: line: $nosrc"; fi

# zip, unzip: Debian's patch series is applied in a loop over debian/patches/series; a missing or empty series
# must stop the build, not give Info-ZIP without the patches. build() runs with its commands stubbed (tar, patch,
# make, the configure script, install_bin) in a source dir that has the series and the files build() reads.
h=$(alt_scratch)
for r in zip unzip; do
  for c in empty one; do
    d="$h/$r-$c"
    mkdir -p "$d/debian/patches"
    case "$c" in empty) : > "$d/debian/patches/series" ;; one) echo 01-fix.patch > "$d/debian/patches/series" ;; esac
    : > "$d/debian/patches/01-fix.patch"
    echo '-DUNIX -DUNICODE_SUPPORT' > "$d/flags"
    echo copyright > "$d/debian/copyright"
    out=$(bash -eo pipefail -c 'DL=/nonexistent CC=cc CFLAGS= CPPFLAGS= LDFLAGS= JOBS=1
      tar() { :; }; patch() { echo "patched"; }; sh() { :; }; make() { :; }; install_bin() { :; }
      . "$1"; cd "$2"; build' _ "$ALT_TREE/ndk/recipes/$r.sh" "$d" 2>&1)
    rc=$?
    case "$c:$rc" in
      empty:0) bad "$r: build() went on with an empty debian/patches/series" ;;
      empty:*) ok "$r: an empty debian/patches/series stops build() (rc=$rc)" ;;
      one:0) if [ "$out" = patched ]; then ok "$r: build() applies the listed patch"; else bad "$r: listed patch not applied: $out"; fi ;;
      one:*) bad "$r: build() with a one-patch series failed (rc=$rc): $(echo "$out" | tail -n 2 | tr '\n' ' ')" ;;
    esac
  done
done
rm -rf "$h"
[ "$FAILS" -eq 0 ]
