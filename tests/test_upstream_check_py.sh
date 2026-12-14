# shellcheck shell=bash disable=SC1091
# ndk/scripts/upstream-check.py (real script, copied into a tree of made-up recipes) against recorded Repology
# answers, offline: ALT_REPOLOGY_API points at a directory of JSON files (file:// URLs), and for the request headers
# and pacing at a local HTTP server on 127.0.0.1. Each recipe's pinned VERSION is compared with the newest
# ("newest"/"unique" status) version of its Repology project, with a missing component as 0 (26.06 = 26.6.0),
# patch-level words as separators (5.3p20 = 5.3.20), a letter suffix as a later release (3.8a > 3.8) and pre-release
# words as earlier ones: current, outdated (exit 1), newer-line for a recipe
# that follows one release line on purpose, ahead, unknown (no stable version, or no project), error (exit 2 when no
# recipe is outdated); recipe names that differ from the project name are mapped (fd -> fd-find); an unknown recipe
# or option exits 2, -h prints the usage (exit 0).
. "$ALT_TESTS/lib.sh"
h=$(alt_scratch) || exit 2
mkdir -p "$h/ndk/scripts" "$h/ndk/recipes" "$h/api/project"
cp "$ALT_TREE/ndk/scripts/upstream-check.py" "$h/ndk/scripts/"
for r in curl=8.24.0 jq=1.8.2 fd=10.5.2 openssl=3.5.10 iftop=1.0pre4 picocom=2024-07 tree=2.3.2 cacert=2026-11-05 zsh=5.9.2 bash=5.3.20 less=710 7zip=26.06 tmux=3.8; do
  printf 'VERSION=%s\nURL=https://example.org/%s.tar.gz\n' "${r#*=}" "${r%%=*}" > "$h/ndk/recipes/${r%%=*}.sh"
done
# pkg REPO VERSION STATUS: one Repology package record
pkg() { printf '{"repo": "%s", "version": "%s", "status": "%s"}' "$1" "$2" "$3"; }
printf '[%s, %s, %s]' "$(pkg a 8.25.0 newest)" "$(pkg b 8.20.0 outdated)" "$(pkg c 8.26.0-rc1 devel)" > "$h/api/project/curl"
printf '[%s]' "$(pkg a 1.8.2 newest)" > "$h/api/project/jq"
printf '[%s]' "$(pkg a 10.5.2 newest)" > "$h/api/project/fd-find"
printf '[%s, %s]' "$(pkg a 3.6.2 newest)" "$(pkg b 3.5.10 outdated)" > "$h/api/project/openssl"
printf '[%s]' "$(pkg a 1.0pre4 unique)" > "$h/api/project/iftop"
printf '[%s]' "$(pkg a 2024.07 newest)" > "$h/api/project/picocom"
printf '[%s]' "$(pkg a 2.3.1 newest)" > "$h/api/project/tree"
printf '[%s]' "$(pkg a 5.9.3-test legacy)" > "$h/api/project/zsh"
printf '[%s]' "$(pkg a 5.3p20 newest)" > "$h/api/project/bash"
printf '[%s]' "$(pkg a 26.6.0 newest)" > "$h/api/project/7zip"
printf '[%s, %s]' "$(pkg a 3.8a newest)" "$(pkg b 3.8 outdated)" > "$h/api/project/tmux"
# run ARGS...: the script against the file:// answers; prints its output and "rc=N"
run() {
  ALT_REPOLOGY_API="file://$h/api" ALT_REPOLOGY_DELAY=0 python3 -I "$h/ndk/scripts/upstream-check.py" "$@" 2>&1
  echo "rc=$?"
}
# col: "recipe pinned newest status" with single spaces (the script aligns the columns)
col() { sed 's/  */ /g'; }
# the text after "error: " is Python's own message (here: no such file)
out=$(run | col | sed 's/ error: .*No such file.*/ error: no such file/')
want="7zip 26.06 26.6.0 current
bash 5.3.20 5.3p20 current
cacert 2026-11-05 - unknown
curl 8.24.0 8.25.0 outdated
fd 10.5.2 10.5.2 current
iftop 1.0pre4 1.0pre4 current
jq 1.8.2 1.8.2 current
less 710 - error: no such file
openssl 3.5.10 3.6.2 newer-line
picocom 2024-07 2024.07 current
tmux 3.8 3.8a outdated
tree 2.3.2 2.3.1 ahead
zsh 5.9.2 - unknown
rc=1"
n=0
while IFS= read -r w; do
  n=$((n + 1))
  g=$(printf '%s\n' "$out" | sed -n "${n}p")
  if [ "$g" = "$w" ]; then ok "upstream-check: ${w%% *}: ${w#* }"; else bad "upstream-check line $n: got '$g', want '$w'"; fi
done <<<"$want"
[ "$(printf '%s\n' "$out" | wc -l)" = "$n" ] || bad "upstream-check: $(printf '%s\n' "$out" | wc -l) lines, want $n"
case "$(run jq fd picocom | col)" in
  *"current"*"current"*"current"$'\n'"rc=0") ok "upstream-check: only current recipes exit 0" ;;
  *) bad "upstream-check jq fd picocom: $(run jq fd picocom | tr '\n' '|')" ;;
esac
case "$(run jq less openssl | col)" in
  *"less 710 - error: "*"newer-line"$'\n'"rc=2") ok "upstream-check: a failed lookup exits 2 when nothing is outdated (newer-line is not outdated)" ;;
  *) bad "upstream-check jq less openssl: $(run jq less openssl | tr '\n' '|')" ;;
esac
case "$(run jq nope)" in
  "upstream-check.py: no recipe nope"$'\n'"usage: "*"rc=2") ok "upstream-check: an unknown recipe exits 2 before any lookup" ;;
  *) bad "upstream-check nope: $(run jq nope | tr '\n' '|')" ;;
esac
case "$(run -x)" in
  "upstream-check.py: unknown option -x"$'\n'"usage: "*"rc=2") ok "upstream-check: an unknown option exits 2" ;;
  *) bad "upstream-check -x: $(run -x | tr '\n' '|')" ;;
esac
case "$(run -h)" in
  "usage: python3 -I ndk/scripts/upstream-check.py [-h] [RECIPE...]"$'\n'"rc=0") ok "upstream-check: -h prints the usage, exit 0" ;;
  *) bad "upstream-check -h: $(run -h | tr '\n' '|')" ;;
esac
# over HTTP: the request path, the User-Agent with the repository link, and the pause between requests (default 1 s)
if python3 -I - "$h" <<'PY'
import http.server, json, os, subprocess, sys, threading, time
h = sys.argv[1]
seen = []
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        seen.append((self.path, self.headers.get('User-Agent'), time.monotonic()))
        body = open(os.path.join(h, 'api', self.path.split('/api/v1/', 1)[1]), 'rb').read()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, *a):
        pass
s = http.server.HTTPServer(('127.0.0.1', 0), H)
threading.Thread(target=s.serve_forever, daemon=True).start()
env = dict(os.environ, ALT_REPOLOGY_API='http://127.0.0.1:%d/api/v1' % s.server_port)
env.pop('ALT_REPOLOGY_DELAY', None)
r = subprocess.run([sys.executable, '-I', os.path.join(h, 'ndk/scripts/upstream-check.py'), 'jq', 'fd'],
                   env=env, capture_output=True, text=True, timeout=60)
s.shutdown()
assert r.returncode == 0, r
assert [p for p, u, t in seen] == ['/api/v1/project/jq', '/api/v1/project/fd-find'], seen
assert all(u == 'android-linux-tools-upstream-check/1 (+https://git.digtvbg.com/ivangotoy/android-linux-tools)'
           for p, u, t in seen), seen
assert seen[1][2] - seen[0][2] >= 0.95, seen
PY
then
  ok "upstream-check: HTTP requests carry the User-Agent with the repository link, one request per second"
else
  bad "upstream-check over HTTP (see above)"
fi
rm -rf "$h"
[ "$FAILS" -eq 0 ]
