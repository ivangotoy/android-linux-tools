# build-ndk.sh (real script): the builder container must not share the build host's network namespace, so the
# upstream build code it runs (configure, make, build scripts) cannot reach services that listen only on the build
# host's loopback interface. docker and systemd-run are stubs that pass the script's own container flags to a probe
# container (alpine:3.22, through alt_drun) in place of the builder image; a listener on host 127.0.0.1 records any connection.
# Positive control: the same probe with host networking reaches the listener.
. "$ALT_TESTS/lib.sh"
command -v docker >/dev/null || { echo "tests: missing host tool docker" >&2; exit 2; }
docker image inspect alpine:3.22 >/dev/null 2>&1 || { echo "tests: docker image alpine:3.22 missing" >&2; exit 2; }
h=$(alt_scratch) || exit 2
mkdir -p "$h/tree" "$h/bin"
cp "$ALT_TREE/build-ndk.sh" "$h/tree/"
# listener on host 127.0.0.1 (free port chosen by the kernel): writes its port, then "connected" for every connection;
# ends by itself when $h/stop appears or after 300 s
python3 -I - "$h" <<'PY' &
import os, socket, sys, time
h = sys.argv[1]
s = socket.socket(); s.bind(("127.0.0.1", 0)); s.listen(8); s.settimeout(0.5)
open(h + "/port.tmp", "w").write(str(s.getsockname()[1])); os.rename(h + "/port.tmp", h + "/port")
end = time.time() + 300
while time.time() < end and not os.path.exists(h + "/stop"):
    try:
        c, _ = s.accept(); c.close(); open(h + "/hits", "a").write("connected\n")
    except socket.timeout:
        pass
PY
lpid=$!
for _ in $(seq 100); do [ -f "$h/port" ] && break; sleep 0.1; done
port=$(cat "$h/port" 2>/dev/null)
[ -n "$port" ] || { echo "tests: listener did not start" >&2; touch "$h/stop"; wait "$lpid"; rm -rf "$h"; exit 2; }
# docker stub: `buildx` does nothing; `run` keeps every flag of the script before the builder image and runs the probe
# in its place through alt_drun (bounded, named, removed), with the real docker (the stub directory off PATH)
probe="nc 127.0.0.1 $port </dev/null >/dev/null 2>&1 && echo probe-connected || echo probe-refused"
cat > "$h/bin/docker" <<EOF
#!/usr/bin/env bash
case "\$1" in run) shift ;; *) exit 0 ;; esac
a=()
for x in "\$@"; do
  [ "\$x" = android-linux-tools-ndk:r30 ] && break
  a+=("\$x")
done
PATH=\${PATH#"$h/bin:"}
. "$ALT_TESTS/lib.sh"
ALT_DRUN_TIMEOUT=60 alt_drun build-ndk "\${a[@]}" alpine:3.22 sh -c '$probe'
EOF
# systemd-run stub: drops its own options (up to the docker command), runs the command
cat > "$h/bin/systemd-run" <<'EOF'
#!/usr/bin/env bash
while [ $# -gt 0 ] && [ "$1" != docker ]; do shift; done
exec "$@"
EOF
chmod +x "$h/bin/docker" "$h/bin/systemd-run"

# positive control: host networking reaches the listener
ctl=$(ALT_DRUN_TIMEOUT=60 alt_drun control --network host alpine:3.22 sh -c "$probe" 2>&1)
sleep 1
if [ "$ctl" = probe-connected ] && grep -q connected "$h/hits" 2>/dev/null; then
  ok "build-ndk.sh network: control probe with host networking reaches the host loopback listener"
else
  bad "build-ndk.sh network: control probe did not reach the listener ($ctl): the test cannot tell"
fi
rm -f "$h/hits"
out=$(cd "$h/tree" && PATH="$h/bin:$PATH" JOBS=1 MEM=256M bash ./build-ndk.sh 2>&1)
rc=$?
sleep 1
if [ "$rc" -eq 0 ] && [ "$out" = probe-refused ] && [ ! -s "$h/hits" ]; then
  ok "build-ndk.sh network: the builder container cannot reach a service on the build host's loopback interface"
else
  bad "build-ndk.sh network: rc=$rc probe=$(echo "$out" | tr '\n' '|') listener=$(cat "$h/hits" 2>/dev/null | tr '\n' ' ')"
fi
touch "$h/stop"
wait "$lpid"
rm -rf "$h"
[ "$FAILS" -eq 0 ]
