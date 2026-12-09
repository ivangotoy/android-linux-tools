# ndk/module/dns-servers (real script) under busybox ash (alpine:3.22, no network) with stub dumpsys and getprop
# (made-up dumps in the shape of "dumpsys connectivity", documentation addresses only): it prints the DNS servers of
# the active default network only (not those of another network, also not of network 1000 when 100 is active),
# without the leading "/" (or "host/") and without duplicates, skips entries that are not addresses, and falls back to
# getprop net.dns1/net.dns2 when there is no active network, no DnsAddresses line for it, or no dumpsys at all.
. "$ALT_TESTS/lib.sh"
command -v docker >/dev/null || { echo "tests: missing host tool docker" >&2; exit 2; }
docker image inspect alpine:3.22 >/dev/null 2>&1 || { echo "tests: docker image alpine:3.22 missing" >&2; exit 2; }
h=$(alt_scratch) || exit 2
mkdir -p "$h/stub" "$h/dumps"
cp "$ALT_TREE/ndk/module/dns-servers" "$h/dns-servers"
# dumpsys connectivity prints /d/$ALT_DUMP (no dump file: dumpsys fails); getprop NAME prints $ALT_<NAME without dots>
printf '#!/bin/sh\n[ "$1" = connectivity ] && cat "/d/$ALT_DUMP"\n' > "$h/stub/dumpsys"
printf '#!/bin/sh\ncase "$1" in net.dns1) echo "${ALT_netdns1:-}" ;; net.dns2) echo "${ALT_netdns2:-}" ;; esac\n' > "$h/stub/getprop"
chmod 755 "$h/stub/dumpsys" "$h/stub/getprop"
cat > "$h/dumps/normal" <<'EOF'
Active default network: 100
Current Networks:
  NetworkAgentInfo{network{1000}  handle{4294967296} ni{MOBILE CONNECTED} lp{{InterfaceName: rmnet0 DnsAddresses: [ /203.0.113.7,/2001:db8::7 ] Domains: null}}}
  NetworkAgentInfo{network{100}  handle{429496729612} ni{WIFI CONNECTED} lp{{InterfaceName: wlan0 LinkAddresses: [ 192.0.2.10/24 ] DnsAddresses: [ /192.0.2.53,/2001:db8::53%wlan0,/192.0.2.53 ] Domains: null}}}
  NetworkAgentInfo{network{101}  handle{1} ni{VPN CONNECTED} lp{{InterfaceName: tun0 DnsAddresses: [ /198.51.100.9 ] Domains: null}}}
EOF
cat > "$h/dumps/junk" <<'EOF'
Active default network: 100
  NetworkAgentInfo{network{100}  ni{WIFI CONNECTED} lp{{InterfaceName: wlan0 DnsAddresses: [ /192.0.2.1;reboot,/localhost,/$(id),dns.example/192.0.2.3,/192.0.2.2 ] Domains: null}}}
EOF
cat > "$h/dumps/none" <<'EOF'
Active default network: none
  NetworkAgentInfo{network{100}  ni{WIFI DISCONNECTED} lp{{InterfaceName: wlan0 DnsAddresses: [ /192.0.2.53 ] Domains: null}}}
EOF
cat > "$h/dumps/nodns" <<'EOF'
Active default network: 100
  NetworkAgentInfo{network{100}  ni{WIFI CONNECTED} lp{{InterfaceName: wlan0 LinkAddresses: [ 192.0.2.10/24 ] Domains: null}}}
EOF
cat > "$h/run.sh" <<'SH'
export PATH=/stub:$PATH
for c in normal junk none nodns nodumpsys empty; do
  case $c in
    nodumpsys) rm /stub/dumpsys ;;
    empty) ALT_netdns1= ALT_netdns2= ;;
  esac
  echo "== [$c]"
  ALT_DUMP=$c sh /w/dns-servers 2>&1; echo "rc=$?"
done
SH
out=$(alt_drun dns-servers --network none -e ALT_netdns1=198.51.100.1 -e ALT_netdns2=198.51.100.2 \
  -v "$h/stub:/stub" -v "$h/dumps:/d:ro" -v "$h/dns-servers:/w/dns-servers:ro" -v "$h/run.sh:/run.sh:ro" alpine:3.22 sh /run.sh 2>&1)
sect() { printf '%s\n' "$out" | awk -v k="== [$1]" '$0 == k {p = 1; next} /^== \[/ {p = 0} p'; }
check() {
  if [ "$(sect "$1")" = "$2" ]; then ok "dns-servers $3"; else bad "dns-servers $3: $(sect "$1" | tr '\n' '|')"; fi
}
check normal '192.0.2.53
2001:db8::53%wlan0
rc=0' "prints the active network's servers once each, not those of network 1000 or 101"
check junk '192.0.2.3
192.0.2.2
rc=0' "skips DnsAddresses entries that are not addresses, keeps the address of host/address"
check none '198.51.100.1
198.51.100.2
rc=0' "falls back to net.dns1/net.dns2 without an active default network"
check nodns '198.51.100.1
198.51.100.2
rc=0' "falls back to net.dns1/net.dns2 when the active network has no DnsAddresses"
check nodumpsys '198.51.100.1
198.51.100.2
rc=0' "falls back to net.dns1/net.dns2 without dumpsys"
check empty 'rc=0' "prints nothing (exit 0) when no server is known"
rm -rf "$h"
[ "$FAILS" -eq 0 ]
