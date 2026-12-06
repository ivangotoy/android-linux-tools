# ndk/Dockerfile: every curl download of the builder image retries like CURL_FETCH in ndk/build.sh, a connection
# the server resets included (--retry alone skips that error; --retry-all-errors retries it too)
. "$ALT_TESTS/lib.sh"
df="$ALT_TREE/ndk/Dockerfile"
# curl invocations: "curl -..." anywhere on a line (RUN curl, && curl); the apt package list names curl without options
calls=$(grep -nE '(^|[[:space:]])curl[[:space:]]+-' "$df")
miss=$(printf '%s\n' "$calls" | grep -v -e '--retry-all-errors' | grep . ; printf '%s\n' "$calls" | grep -vE -- '--retry [0-9]+' | grep .)
if [ -z "$calls" ]; then
  bad "Dockerfile: no curl invocation found"
elif [ -n "$miss" ]; then
  bad "Dockerfile: curl without --retry N and --retry-all-errors: $(printf '%s\n' "$miss" | cut -d: -f1 | sort -un | tr '\n' ' ')"
else
  ok "Dockerfile: all $(printf '%s\n' "$calls" | wc -l) curl downloads have --retry and --retry-all-errors"
fi
[ "$FAILS" -eq 0 ]
