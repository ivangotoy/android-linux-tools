VERSION=1.10.7
URL=https://www.tcpdump.org/release/libpcap-$VERSION.tar.xz
SHA256=68fa62cffb974f4275641ce14c2e2d75739251f30e00e6a0900903b247d76a03
CHECKSUM_SOURCE="detached signature $URL.sig, The Tcpdump Group key 1F166A5742ABB9E0249A8D30E089DEF1D9C15D0D"
LICENSE="BSD-3-Clause AND BSD-2-Clause AND BSD-4-Clause AND BSD-4-Clause-UC AND BSD-4-Clause-Shortened"
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices arcnet.h atmuni31.h bpf_dump.c bpf_filter.c bpf_image.c charconv.h \
    diag-control.h etherent.c ethertype.h extract.h fad-getad.c fmtutils.c fmtutils.h ftmacros.h gencode.c gencode.h \
    grammar.y.in ieee80211.h llc.h nametoaddr.c nametoaddr.h nlpid.h optimize.c optimize.h pcap-common.c \
    pcap-common.h pcap-int.h pcap-linux.c pcap-netfilter-linux.c pcap-netfilter-linux.h pcap-types.h \
    pcap-usb-linux-common.h pcap-util.c pcap-util.h pcap.c pcap.h pcap/bpf.h pcap/can_socketcan.h \
    pcap/compiler-tests.h pcap/dlt.h pcap/funcattrs.h pcap/ipnet.h pcap/namedb.h pcap/nflog.h pcap/pcap-inttypes.h \
    pcap/pcap.h pcap/sll.h pcap/socket.h pcap/usb.h pcap/vlan.h pflog.h portability.h ppp.h savefile.c scanner.l \
    sf-pcap.c sf-pcap.h sf-pcapng.c sf-pcapng.h sunatmpos.h thread-local.h varattrs.h
  configure_std --with-pcap=linux --without-libnl --disable-dbus --disable-rdma --disable-bluetooth \
    --disable-usb --disable-netmap --without-dpdk --disable-remote
  make -j"$JOBS"
  install_lib
}
