VERSION=4.99.7
URL=https://www.tcpdump.org/release/tcpdump-$VERSION.tar.xz
SHA256=39675dfa06fb0e99be8da5d4a1784acbaab58ae0870231d956ff7870cb99eec1
CHECKSUM_SOURCE="detached signature $URL.sig, The Tcpdump Group key 1F166A5742ABB9E0249A8D30E089DEF1D9C15D0D"
LICENSE="BSD-3-Clause AND BSD-2-Clause AND BSD-4-Clause AND BSD-4-Clause-UC AND BSD-4-Clause-Shortened AND ISC AND BSD-4.3RENO"
DEPS="libpcap"
# resolves host names (getaddrinfo/gethostbyname2/getnameinfo): link against the system libc for netd DNS
LINKAGE=dynamic
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices addrtostr.c addrtostr.h af.c af.h ascii_strcasecmp.c ascii_strcasecmp.h \
    atm.h checksum.c cpack.c cpack.h mpls.h nameser.h netdissect-alloc.c netdissect-alloc.h netdissect-ctype.h \
    netdissect.c netdissect.h nfsfh.h openflow.h parsenfsfh.c ppp.h print-802_11.c print-ahcp.c print-aodv.c \
    print-aoe.c print-ascii.c print-atm.c print-babel.c print-beep.c print-bgp.c print-bootp.c print-calm-fast.c \
    print-carp.c print-cfm.c print-cnfp.c print-dccp.c print-dtp.c print-eap.c print-eigrp.c print-enc.c \
    print-forces.c print-geneve.c print-geonet.c print-gre.c print-hncp.c print-hsrp.c print-ip6opts.c print-ipoib.c \
    print-lisp.c print-lldp.c print-loopback.c print-lwapp.c print-lwres.c print-m3ua.c print-macsec.c \
    print-mobility.c print-mpcp.c print-mpls.c print-msdp.c print-msnlb.c print-nflog.c print-nsh.c print-olsr.c \
    print-openflow-1.0.c print-openflow-1.3.c print-openflow.c print-radius.c print-realtek.c print-resp.c \
    print-rpki-rtr.c print-rsvp.c print-sctp.c print-sflow.c print-slow.c print-snmp.c print-stp.c print-sunatm.c \
    print-sunrpc.c print-syslog.c print-tcp.c print-telnet.c print-timed.c print-token.c print-udld.c \
    print-unsupported.c print-usb.c print-vqp.c print-vrrp.c print-vsock.c print-vtp.c print-vxlan-gpe.c \
    print-zephyr.c print-zeromq.c rpc_auth.h rpc_msg.h slcompress.h status-exit-codes.h timeval-operations.h
  configure_std --without-crypto --without-cap-ng --without-smi --disable-local-libpcap
  make -j"$JOBS"
  install_bin tcpdump tcpdump
}
