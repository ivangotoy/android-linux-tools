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
  alt_source_notices LICENSE.source-notices addrtoname.c addrtoname.h addrtostr.c addrtostr.h af.c af.h ah.h \
    appletalk.h ascii_strcasecmp.c ascii_strcasecmp.h atm.h chdlc.h checksum.c compiler-tests.h cpack.c cpack.h \
    diag-control.h ethertype.h extract.h fptype.c fptype.h ftmacros.h funcattrs.h gmpls.c gmpls.h in_cksum.c \
    interface.h ip.h ip6.h ipproto.c ipproto.h l2vpn.c l2vpn.h llc.h machdep.c machdep.h mpls.h nameser.h \
    netdissect-alloc.c netdissect-alloc.h netdissect-ctype.h netdissect-stdinc.h netdissect.c netdissect.h nfs.h \
    nfsfh.h nlpid.c nlpid.h ntp.c ntp.h openflow.h ospf.h oui.c oui.h parsenfsfh.c pcap-missing.h pflog.h ppp.h \
    print-802_11.c print-802_15_4.c print-ah.c print-ahcp.c print-aodv.c print-aoe.c print-ap1394.c print-arcnet.c \
    print-arp.c print-ascii.c print-atalk.c print-atm.c print-babel.c print-bcm-li.c print-beep.c print-bfd.c \
    print-bgp.c print-bootp.c print-brcmtag.c print-bt.c print-calm-fast.c print-carp.c print-cdp.c print-cfm.c \
    print-chdlc.c print-cip.c print-cnfp.c print-dccp.c print-decnet.c print-dhcp6.c print-domain.c print-dsa.c \
    print-dtp.c print-dvmrp.c print-eap.c print-egp.c print-eigrp.c print-enc.c print-esp.c print-ether.c \
    print-fddi.c print-forces.c print-fr.c print-frag6.c print-ftp.c print-geneve.c print-geonet.c print-gre.c \
    print-hncp.c print-hsrp.c print-http.c print-icmp.c print-icmp6.c print-igmp.c print-igrp.c print-ip-demux.c \
    print-ip.c print-ip6.c print-ip6opts.c print-ipcomp.c print-ipfc.c print-ipoib.c print-ipx.c print-isakmp.c \
    print-isoclns.c print-juniper.c print-krb.c print-l2tp.c print-lane.c print-ldp.c print-lisp.c print-llc.c \
    print-lldp.c print-lmp.c print-loopback.c print-lspping.c print-lwapp.c print-lwres.c print-m3ua.c \
    print-macsec.c print-mobile.c print-mobility.c print-mpcp.c print-mpls.c print-mptcp.c print-msdp.c \
    print-msnlb.c print-nflog.c print-nfs.c print-nsh.c print-ntp.c print-null.c print-olsr.c print-openflow-1.0.c \
    print-openflow-1.3.c print-openflow.c print-ospf.c print-ospf6.c print-pflog.c print-pgm.c print-pim.c \
    print-pktap.c print-ppp.c print-pppoe.c print-pptp.c print-ptp.c print-radius.c print-raw.c print-realtek.c \
    print-resp.c print-rip.c print-ripng.c print-rpki-rtr.c print-rsvp.c print-rt6.c print-rtsp.c print-rx.c print-sctp.c \
    print-sflow.c print-sip.c print-sl.c print-sll.c print-slow.c print-smtp.c print-snmp.c print-someip.c \
    print-ssh.c print-stp.c print-sunatm.c print-sunrpc.c print-symantec.c print-syslog.c print-tcp.c print-telnet.c \
    print-tftp.c print-timed.c print-tipc.c print-token.c print-udld.c print-udp.c print-unsupported.c print-usb.c \
    print-vqp.c print-vrrp.c print-vsock.c print-vtp.c print-vxlan-gpe.c print-vxlan.c print-wb.c print-whois.c \
    print-zep.c print-zephyr.c print-zeromq.c print.c print.h rpc_auth.h rpc_msg.h signature.c signature.h \
    slcompress.h status-exit-codes.h tcp.h tcpdump.c timeval-operations.h udp.h util-print.c varattrs.h
  configure_std --without-crypto --without-cap-ng --without-smi --disable-local-libpcap
  make -j"$JOBS"
  install_bin tcpdump tcpdump
}
