# libtirpc (transport-independent RPC) for mount.nfs; no GSS
VERSION=1.3.8
URL=https://downloads.sourceforge.net/project/libtirpc/libtirpc/$VERSION/libtirpc-$VERSION.tar.bz2
SHA256=8839959bfcc7a0f4c609d8e4f53f1c67ae33de23775ec35beb39ff15adf11920
CHECKSUM_SOURCE="SHA1 fe35ce7e81ccfa974c74ced9ac725207af9fa318 shown on the SourceForge files page of the release (verified at pin time); no upstream signature"
LICENSE="BSD-3-Clause AND BSD-2-Clause"
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices src/auth_none.c src/auth_unix.c src/authunix_prot.c src/bindresvport.c \
    src/clnt_dg.c src/clnt_fd_locks.h src/clnt_generic.c src/clnt_perror.c src/clnt_vc.c src/debug.c src/debug.h \
    src/getnetconfig.c src/getnetpath.c src/netname.c src/nis.h src/pmap_clnt.c src/pmap_getport.c src/pmap_prot.c \
    src/rpc_com.h src/rpc_commondata.c src/rpc_generic.c src/rpc_prot.c src/rpc_soc.c src/rpcb_clnt.c \
    src/rpcb_prot.c src/svc_dg.c src/svc_simple.c src/svc_vc.c src/xdr.c src/xdr_array.c src/xdr_mem.c src/xdr_rec.c \
    tirpc/reentrant.h tirpc/rpc/auth.h tirpc/rpc/auth_des.h tirpc/rpc/auth_unix.h tirpc/rpc/clnt.h \
    tirpc/rpc/clnt_soc.h tirpc/rpc/key_prot.h tirpc/rpc/nettype.h tirpc/rpc/pmap_clnt.h tirpc/rpc/pmap_prot.h \
    tirpc/rpc/pmap_rmt.h tirpc/rpc/raw.h tirpc/rpc/rpc.h tirpc/rpc/rpc_com.h tirpc/rpc/rpc_msg.h \
    tirpc/rpc/rpcb_clnt.h tirpc/rpc/rpcb_prot.h tirpc/rpc/rpcent.h tirpc/rpc/svc.h tirpc/rpc/svc_auth.h \
    tirpc/rpc/svc_dg.h tirpc/rpc/svc_mt.h tirpc/rpc/svc_soc.h tirpc/rpc/types.h tirpc/rpc/xdr.h tirpc/un-namespace.h
  # the netconfig database (transports for rpcbind queries, NFSv3 mounts) is read from the module's runtime tree:
  # Android has no /etc/netconfig
  sed -i 's|#define NETCONFIG "/etc/netconfig"|#define NETCONFIG "/system/etc/android-linux-tools/etc/netconfig"|' tirpc/netconfig.h
  grep -q android-linux-tools/etc/netconfig tirpc/netconfig.h
  configure_std --disable-gssapi
  make -j"$JOBS"
  install_lib install
  # the netconfig file for dependants that ship it (nfs-utils)
  mkdir -p "$PKGDIR/etc"
  cp doc/netconfig "$PKGDIR/etc/netconfig"
}
