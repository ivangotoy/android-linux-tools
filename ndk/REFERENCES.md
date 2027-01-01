# NDK build references

Per tool: how other projects build it for Android/bionic (or for other cross targets), and what this
repository's recipe does and why.

How to read this file:
- "Sources checked" lists what the survey looked at (URL or repository path, commit hash or date as observed
  when it was surveyed on 2026-11-08) and what each source does. "absent" means the project has no package for
  the tool.
- "Chosen approach" is what `ndk/recipes/<name>.sh` does as of the version of its section; the sections of later
  versions ("v2.4 additions" and on, "More programs of recipes that already existed") add to it (more programs and
  make targets, patches, changed paths), and the API level is the one of `ndk/lib/env.sh` (35; sections written at
  the earlier floor name 29). Configure flags are given in addition to the
  common ones from `ndk/lib/env.sh` (`--host=aarch64-linux-android --build=x86_64-pc-linux-gnu --prefix=/usr
  --sysconfdir=/etc --localstatedir=/var --disable-shared --enable-static --disable-nls`). Patches are in
  `ndk/patches/<name>/`; their headers explain each change and where it came from.
- "Why" gives the reason. Where the survey recommended something else, the difference is noted.
- `[I]` = inferred by the survey, not verified. `[U]` = unverified.

Builder facts (`ndk/Dockerfile`, `ndk/lib/env.sh`):
- Android NDK r30 (LTS), Pkg.Revision 30.0.16248370, `android-ndk-r30-linux.zip` SHA-1
  `5107f898313790e449e87eee2183d9a20602dee9`, as published on developer.android.com/ndk/downloads and in
  dl.google.com/android/repository/repository2-3.xml (the Dockerfile also checks the size and a SHA-256 recorded
  at pin time).
- Debian trixie-slim base pinned by digest, packages from snapshot.debian.org `20261101T000000Z`.
  A second layer after the NDK adds `g++` and `xxd` from the same snapshot (LLVM native tablegen, bpftrace stdlib embedding).
- Two more layers after those (v2.5, for eCapture): Go 1.27.3 `go1.27.3.linux-amd64.tar.gz` from dl.google.com,
  checked against its size (70588678) and the SHA-256 `65efbc80fdc1fa2cd2631cad5b481777a68e8725f34e89f50fc6ac714e379b40`
  that go.dev/dl/?mode=json publishes (the detached `.asc` signature, Google Linux Packages Signing Authority
  `EB4C1BFD4F042F6DDDCCEC917721F63BD38B4796`, was verified at pin time), installed in `/opt/go` with
  `GOTOOLCHAIN=local` and `GOTELEMETRY=off`; and Debian trixie `bc` 1.07.1-4 from the same snapshot, fetched by
  its content address `snapshot.debian.org/file/3a6da630d418b7d971f0025c0a1e00ccb4375843/bc_1.07.1-4_amd64.deb` and
  checked against the SHA-256 in that snapshot's Packages index (`d055a11f0f9c5f8fe78b31d502c01dfe46ddf9c24f753aaddadaaff95fcc75ad`);
  apt installs it with its dependency libreadline8t64. The NDK pin pattern (release, size, published hash) is
  followed for Go; `bc` is only used by the kernel's `make prepare`.
- Two more layers after those (v2.6): Rust 1.99.1 from static.rust-lang.org (`dist/2026-10-15/`):
  `rust-1.99.1-x86_64-unknown-linux-gnu.tar.xz` (size 210515736, SHA-256
  `231fcae47ee950621374725b5fc3b5441d2fbda2955ac45dd7dc816d8876cfe7`; `rustc`, `cargo` and the builder's standard
  library are installed from it) and `rust-std-1.99.1-aarch64-linux-android.tar.xz` (size 30404588, SHA-256
  `7463b06bb5f734c02d3bac967538b4de4da910fb90668398bc21b10b5620e35d`), both checked against the `xz_hash` values of
  `dist/channel-rust-1.99.1.toml`; the detached `.asc` signatures (Rust Language Tag and Release Signing Key
  `108F66205EAEB0AAA8DD5E1C85AB96E6FA1BE5FE`, from static.rust-lang.org/rust-key.gpg.ascii) were verified at pin
  time. Installed in `/opt/rust` with the tarballs' `install.sh`; no rustup. And Debian trixie `libelf-dev` and
  `zlib1g-dev` from the same snapshot: headers and libraries of the builder itself, for the native bootstrap
  bpftools of the libbpf-tools and perf recipes.
- Target `aarch64-linux-android`, API 35, compiler `aarch64-linux-android35-clang`, `llvm-ar`/`ld.lld`.
- CFLAGS `-O2 -g0 -fPIC -fstack-protector-strong -D_FORTIFY_SOURCE=2 -ffunction-sections -fdata-sections` plus
  `-ffile-prefix-map` for the build paths; LDFLAGS `-Wl,--gc-sections -Wl,--build-id=sha1`; `pkgconf --static`
  with `PKG_CONFIG_LIBDIR` limited to the build prefix.

## Cross-cutting decisions

- **Per-recipe sysroot:** each recipe builds against a private prefix that contains only its declared (transitive)
  dependencies (`ndk/build.sh` `mk_sysroot`). A first version used one shared prefix, and two clean builds then
  differed: mtr's configure auto-detected libcap when libcap happened to be built earlier. With the private sysroots
  two `./build-ndk.sh --clean` runs give byte-identical binaries and ZIP.

### API level 35
- API 35 is Android 15, the oldest Android version the module targets. A lower floor only hides newer
  bionic functions and forces fallbacks (API 29 needed a curl workaround for `memset_explicit`, API 34).
- `customize.sh` aborts the install when the root manager's `API` is below this level, and when its `ARCH` is not
  `arm64`; `ndk/scripts/stage.py` writes `API` of `ndk/lib/env.sh` into the staged `customize.sh` (`@API@`), so the
  check has no second copy of the number. A check is skipped when the manager does not set its variable.
- From API 33 bionic has `backtrace()`; in a static link `backtrace_symbols()` needs `dladdr()`
  from libdl, so the htop recipe hides `execinfo.h` (crash-handler backtraces are not needed).
- Static binaries carry the NDK's newest Android note (37) because r30 ships `crtbegin_static.o`
  only for its newest level; they are compiled against API-35 headers.

### Static vs dynamic linkage
The default is fully static (`-static`, NDK `libc.a`; for libtool `-all-static`). A static binary cannot use
Android's DNS, though, because static bionic has no netd client (verified in the sources below):
- bionic `libc/bionic/NetdClient.cpp` contains `#ifdef LIBC_STATIC #error NetdClient.cpp should NOT be included in
  static libc builds.`. This file is the one that dlopen()s `libnetd_client.so` and installs
  `netdClientInitDnsOpenProxy`.
- bionic `libc/bionic/NetdClientDispatch.cpp`: the default dispatch is `fallBackDnsOpenProxy() { return -1; }`.
- bionic `libc/dns/net/getaddrinfo.c` `android_getaddrinfo_proxy()` calls
  `fdopen(__netdClientDispatch.dnsOpenProxy(), "r+")`. When that returns NULL the result is `EAI_SYSTEM`, and the
  caller falls back to the in-process resolver. That resolver ignores resolv.conf (`res_init.c`: `#ifndef
  ANDROID_CHANGES /* IGNORE resolv.conf in Android */`). It takes nameservers only from
  `_resolv_populate_res_for_net()` (res_cache.c), which only netd fills in. Lookups therefore fail, and only
  `/system/etc/hosts` works.
- `gethostbyaddr`/`getnameinfo` behave the same way (gethnamaddr.c, around lines 794/897, use `dnsOpenProxy`).
- The strings in NDK r30 `libc.a` confirm this: `android_getaddrinfo_proxy`, `__netdClientDispatch`,
  `/system/etc/hosts` are present, and there is no dnsproxyd path.
- netd `client/NetdClient.cpp` `dns_open_proxy()` connects to `/dev/socket/dnsproxyd`
  (AF_UNIX, SOCK_STREAM).
- Survey heads: platform/bionic 731631f3 (2025-03-26), platform/system/netd e11b8688 (2025-03-24).
- Independent confirmation: https://github.com/osm0sis/android-busybox-ndk patch `050-b-xconnect-dietlibc.patch`
  (2019), "static compilation issues with bionic's getaddrinfo() returning only null instead of opening the
  expected connection to /dev/socket/dnsproxyd". Also `050-c-dietlibc-dnscruft.patch` (last commit a02f8962,
  2021-05-06), "bionic libc's property_get and __sys_property_get fail for statically compiled binaries".

The rule applied:
- Any binary that calls the libc resolver is built `LINKAGE=dynamic`. Calls were checked with `llvm-nm` on the
  unstripped binaries, for `getaddrinfo`, `gethostbyname2`, `gethostbyaddr` and `getnameinfo`.
- A dynamic binary is a PIE that links only the system bionic `libc.so`/`libm.so`/`libdl.so` (API 35 stubs),
  plus `libz.so` for the programs that use zlib (curl, git and its HTTP helpers, nmap, dropbear, dbclient, dropbearkey, dropbearconvert, adb,
  fastboot, the sparse and super image tools, fio, ltrace, trace-cmd). Every third-party library is linked statically from the build prefix. There is no
  `$MODDIR/lib` and no RUNPATH.
- Dynamic (v2.2): nft, ipset, wg, wg-quick, awg, awg-quick, ip, tc, ss, bridge, mount.cifs, iperf3, tcpdump,
  curl, dig, host, mtr, socat, rsync, traceroute, arping, tracepath, ncat, iftop.
- Static: everything else (for example conntrack, nfct, drill, mtr-packet, strace, bpftool, bpftrace).
- Option (B) of the survey was rejected: a static binary with a `--wrap=getaddrinfo` shim speaking the dnsproxyd
  protocol would be new code with no upstream reference to cite.

### CONFIG_SITE generated from the NDK headers
- `ndk/build.sh` runs `ndk/lib/api-site.py` on `$SYSROOT/usr/include`. For every function declared with
  `__INTRODUCED_IN(N)` where N > API (35), it writes `ac_cv_func_X=no` and `ac_cv_have_decl_X=no`, and `env.sh` exports
  the result as `CONFIG_SITE`.
- This is needed because a static link sees the whole `libc.a`, so autoconf's link-only `AC_CHECK_FUNCS` "finds"
  functions that the API-35 headers hide. Example: `memset_explicit` (API 34) broke curl.
- Examples hidden at API 35: `qsort_r`/`sig2str` (36), `sched_setattr`/`free_sized` (37). The survey was done at
  the earlier API 29 floor, where `renameat2`/`statx`/`memfd_create` (30), `preadv2` (33) and
  `copy_file_range`/`close_range` (34) were hidden as well; per-tool notes below that say "at 29" or "post-29"
  come from that survey.

### DNS without resolv.conf
- Dynamic tools resolve with `getaddrinfo`, which goes through bionic `libc.so` to netd (dnsproxyd).
- drill talks to a DNS server directly and never calls the libc resolver. Its flag in `ndk/tools.tsv` is `dns`.
  When the user gives no `@server`, the generated wrapper (`ndk/scripts/stage.py`) adds `@<first server>`. The
  server comes from `$ALTDIR/share/android-linux-tools/dns-servers`, which reads the `DnsAddresses` of the
  "Active default network" from `dumpsys connectivity`, falls back to `getprop net.dns1/net.dns2`, and never prints
  a public resolver. Nothing reads or writes resolv.conf.
- BIND's dig and host (v2.1) read `/etc/resolv.conf` and otherwise fall back to `::1`/`127.0.0.1`. Their flag
  in `ndk/tools.tsv` is `dnsenv`: the wrapper exports `ALT_DNS_SERVERS` (all servers from `dns-servers`, space
  separated) unless already set, and `ndk/patches/bind/0002-dighost-android-dns-servers.patch` makes
  `setup_system()` use that list when neither `@server` / host's server argument nor a resolv.conf gave one.
  Server names given as `@dns.google` (or as host's server argument) are resolved with `getaddrinfo`, so both
  are dynamic (netd).
- The v1 resolv.conf overlay (`resolv-refresh`) was only needed by the Alpine (musl) tools. Since v2.1 no
  Alpine tool remains, and since v2.2-r2 the Alpine build code is gone from the repository; `ndk/scripts/check.py`
  fails if `resolv-refresh`, a `lib/` directory or musl/resolv.conf handling in `customize.sh` appears.

### CA store for curl
- Android's `/system/etc/security/cacerts` names files by `openssl x509 -subject_hash_old` (MD5) as `<hash>.<n>`.
  AOSP platform/system/ca-certificates was at 45c7f199 (2025-02-10) with 149 files.
- OpenSSL 3 `by_dir.c` looks up only the SHA-1 "new" hash (`X509_NAME_hash_ex`), so it never finds those names.
  BoringSSL tries both hashes, which is why AOSP curl can use `--with-ca-path`.
- mbedTLS `mbedtls_x509_crt_parse_path()` loads every regular file in the directory regardless of name. That
  ignoring the trailing `-text` dump in each file causes no error is [I] in the survey.
- So curl is built with mbedTLS, with the bundled Mozilla bundle (`$ALTDIR/etc/ssl/cert.pem`) compiled in. The wrapper
  sets `SSL_CERT_DIR=/system/etc/security/cacerts` (`/apex/com.android.conscrypt/cacerts` only if the system
  directory is missing) unless `CURL_CA_BUNDLE`, `SSL_CERT_DIR` or `SSL_CERT_FILE` is set; curl ignores it when
  `--cacert`, `--capath` or `.curlrc` name certificates. As `--cacert` and `--capath` arguments (until v2.9-r14) the
  system store stayed trusted beside a CA file the caller chose.
- Limit: curl checks an `https://` proxy apart, also with `-k`, but reads `SSL_CERT_DIR` only without `-k` and without
  a CA file of the caller. A proxy whose CA is only in the system store then needs
  `--proxy-capath /system/etc/security/cacerts`. The wrapper does not pass it: it would win over `capath` and
  `proxy-capath` in `.curlrc`.
- The survey suggested preferring the apex directory first. The wrapper prefers the system directory.

### Runtime layout: /system/etc/android-linux-tools (v2.2)
Problem (KernelSU with the NoMount metamodule): `/data/adb` is `0700 root`, so for
adb shell (uid 2000), Termux and apps every wrapper failed when it exec'd `$MODDIR/libexec/<tool>`:
`/system/bin/dig[11]: /data/adb/modules/android-linux-tools/libexec/dig: inaccessible or not found`. The wrapper
itself, a new file in the module's `system/bin`, ran fine as uid 2000: what the manager mounts from `system/`
is readable by every uid; what the wrapper read directly from `/data/adb` was not.

Chosen approach: everything a wrapper uses at run time is in the module's `system/etc/android-linux-tools/`,
which is `ALTDIR=/system/etc/android-linux-tools` on the device: `libexec/` (every ELF), `share/terminfo/`,
`etc/ssl/cert.pem`, `etc/alt-tools.map`, and `share/android-linux-tools/` (dns-servers, origins.txt,
MANIFEST.json, phone-test.sh). Wrappers set `ALTDIR`, not `MODDIR`. The compiled-in paths move as well: ncurses
`--with-default-terminfo-dir`/`--with-terminfo-dirs`, curl `--with-ca-bundle`, OpenSSL `--openssldir`. Only the
module metadata (`module.prop`, `customize.sh`, `uninstall.sh`, `META-INF`) and `share/licenses/` stay in the module root.
`customize.sh` sets everything root:root with `u:object_r:system_file:s0` (the label of stock `/system/bin`
programs), `0755` for directories, programs and scripts and `0644` for data.

| Source | What it says / does |
|---|---|
| Magisk developer guide, https://topjohnwu.github.io/Magisk/guides.html | "new files in the module's `system` will be added to the real `/system`"; `set_perm`/`set_perm_recursive` default context `u:object_r:system_file:s0` |
| KernelSU module guide, https://kernelsu.org/guide/module.html | the module's `system` directory is overlaid on `/system`; same `set_perm`/`set_perm_recursive` and default context |
| KernelSU metamodule guide, https://kernelsu.org/guide/metamodule.html | since KernelSU 3.0 a metamodule mounts `system/` (overlayfs or magic mount); must honour `skip_mount` |
| meta-overlayfs README, https://github.com/KernelSU-Modules-Repo/meta-overlayfs | mounts each enabled module's `system/` (and vendor, product, ...) as an overlayfs layer: new subdirectories merge into the lower `/system/etc` |
| NoMount, https://github.com/maxsteeel/nomount (read at bf1847f, 2026-10-22) | README: VFS path injection that can "inject entirely new files into existing system directories". `module/metamount.sh` adds one rule per file/symlink of `system/` (`find -L ... -type f -o -type l`); `kernel/src/nomount.c` `nm_init_prealloc_inode()` gives a virtual directory with no real counterpart `S_IFDIR \| 0755` root:root and a file the mode/uid/gid of the module file, and forwards xattrs (the SELinux label) to the module file |
| APatch module guide, https://apatch.dev/apm-guide.html | `system/` overlaid on `/system` with OverlayFS; same `set_perm` functions and default context |

Why `/system/etc/<id>`: `/system/etc` exists on every device and every manager/metamodule above can add a new
subdirectory under an existing directory (Magisk and magic mount: new files of `system/` are added; overlayfs:
merge; NoMount: per-file rules plus synthesized directories), so no new top-level `/system` directory is needed.
A subdirectory of `/system/bin` would also work but would sit next to the wrappers in a `PATH` directory and in
the rename loop of `customize.sh`. `/system/etc` is where Android keeps non-`PATH` system files, and the
`etc/`, `share/` and `libexec/` names inside keep the v2.1 relative layout. No wrapper or runtime file reads a
`/data/adb` path; only the root checks of `phone-test.sh` read `$MODDIR` (`customize.sh` matches the `MODDIR=` line
of pre-v2.2 wrappers to recognise them).

Temporary files and root: AOSP `rootdir/init.rc` (platform/system/core a3b721a3) creates
`mkdir /data/local 0751 root root` (line 783) and `mkdir /data/local/tmp 0771 shell shell` (line 831), so the shell
user can create, rename and replace entries in `/data/local/tmp` but not in `/data/local`. The module's root-only
directory is `/data/local/android-linux-tools` (each level made with `mkdir -m 700`, used only if it is a directory,
not a symlink, owned by the running uid and writable): the adb key pair of root (`HOME`), and `tmp/` for root's
`TMPDIR` in an opt-in set of three wrappers with TMPDIR unset: `mkfs.erofs` (erofs-utils `lib/diskbuf.c:69-79`),
`iperf3` (`src/iperf_api.c:4974-5012`) and `eu-readelf` (elfutils `src/readelf.c:928-934`), which make temporary
files under `$TMPDIR` and start no other program that could run as another uid with that `TMPDIR`. Every other
wrapper keeps `/data/local/tmp` for an unset `TMPDIR`. perf ignores `TMPDIR` for the temporary files it opens
again by name and, run as root, makes them in `tmp/` itself (perf patch 0001). Every wrapper replaces an inherited `TMPDIR` of
`/data/local/android-linux-tools/tmp` that the caller cannot write with `/data/local/tmp`; the tmux wrapper drops
such an inherited `TMUX_TMPDIR`. tmux run as root without `TMUX_TMPDIR` puts its socket directory in `tmp/`, whatever
`TMPDIR` says, and stops with a message if `tmp/` cannot be used: tmux 3.8a checks the socket directory once
(`tmux.c` make_label), connects later without checking the server's uid (`client.c` client_connect), and a server
can make its client run a command (`client.c` MSG_EXEC, client_exec), so in `/data/local/tmp` the shell user could
swap root's `tmux-0` in between.
adbd sets `TMPDIR=/data/local/tmp` for every shell it starts (packages/modules/adb 1cf2f017
`daemon/shell_service.cpp:277`); AOSP `mkshrc` (external/mksh 15480768) sets no `TMPDIR`. So the root default
applies only where `TMPDIR` is unset (for example a process started by init or an app without it); a root shell
that inherited the adb value keeps `/data/local/tmp` unless `TMPDIR` is unset.

Checks: `ndk/scripts/check.py` fails on `$MODDIR` or `/data/adb` in a wrapper, `/data/adb` in an NDK ELF, an ELF
outside `$ALTDIR/libexec`, or a v2.1 runtime path in the module root.

Multi-call programs (v2.9-r13): `fsck.f2fs`, `mksquashfs`, `unsquashfs`, `mount.nfs` and `git-remote-http` choose
their mode from the base name of `argv[0]`, and the wrappers exec `$ALTDIR/libexec/<name>`, so each name needs a
file of that name in `libexec/`. Up to v2.9-r12 each name was its own copy. A recipe now installs the program once
(`install_bin`) and names the others with `install_link TARGET NAME` (`ndk/lib/env.sh`; the name stays in the
recipe's bins for its wrapper, the map and `alt-list`); `ndk/scripts/stage.py` ships only the target and writes
`etc/alt-links` (`NAME TARGET` per line); `customize.sh` runs `ln -f` for each line in the module's own `libexec/`
(one directory, one file system) before `set_perm_recursive`, so the link shares the target's inode, mode and
label, and calls `abort` with `ln`'s error when a link fails. A hardlink is an ordinary directory entry of a regular
file, so the mount of the module's `system/` tree by the managers above treats it like any other program file;
the ZIP holds no symlink and the wrappers need no `exec -a`. `ndk/scripts/check.py` fails when a listed name is
in the ZIP or its target is not; `ndk/scripts/layout_test.py` (run by `ndk/package.sh`) fails when, after
`customize.sh`, a listed name is not a hardlink of its target. `ci/module-release.sh` takes the size cell of a
linked name in README Contents from its target.

### Header notices of compiled files (alt_source_notices)
- Some compiled files carry their licence only in their own header, with a copyright holder or licence text that the
  project's top-level licence files lack, under terms that ask for the notice in binary copies (BSD, MIT, ISC and
  similar).
- `alt_source_notices` (`ndk/lib/env.sh`) copies those header blocks (or the SPDX lines of an SPDX-only header) of the
  files a recipe lists into `LICENSE.source-notices`. A listed file that is missing or has no such block stops the
  build.
- The lists come from the build trees: files named by dependency files or by objects with defined symbols, minus
  code compiled out (`#if` state, empty objects), archive members no shipped program links, headers that only such
  members (or sources that are not built) include, and builder-only tools.
  Generated files are replaced by their sources (libpcap `grammar.y.in` and `scanner.l`, nfs-utils
  `support/export/mount.x`).
- Licence field: an identifier is added when a listed file is compiled in (a source whose object defines a symbol
  that a shipped program contains, or a header that such a source includes outside a disabled `#if`), by the clause
  structure of its notice. Code that is compiled out is not named (as zsh's `Src/compat.c`).
- Linked bundled code under terms that ask for no notice in binary copies is named in the field too: rsync's
  included zlib and ncdu's `deps/strnatcmp.c` (Zlib), rizin's zlib subproject (Zlib) and its sdb `cdb` code
  (CC-PDDC). The NDK's `libz.a`, which several programs link statically, belongs to the toolchain like bionic
  and is not named.
- What the lists leave as it is:
  - co-holder copyright lines without terms of their own are not copied (libtirpc `bindresvport.c`, tcpdump
    `print-ipoib.c`); the file's notice is;
  - cereal's Boost-licensed lines (BSL-1.0 exempts copies in object code);
  - the CMU `ppp.h` terms (iftop, libpcap, tcpdump), the Sun RPC legend (tcpdump) and L. Peter Deutsch's RFC 1952
    notice on the CRC-32 code of nmap's `nbase/nbase_misc.c` ship as notices, but have no SPDX identifier and are
    not in the field;
  - nfs-utils `support/nfs/exports.c` and `xlog.c` have no copyright line: their terms ask to keep "the above
    copyright notice", and above is only a list of authors.

| Recipe | Files listed | Added to the licence field | Added licence text |
|---|---|---|---|
| amneziawg-tools | 3 | MIT | MIT (SPDX license-list-data v3.29.0, pinned): `LICENSE.MIT.txt` |
| arp-scan | 2 | BSD-3-Clause | - |
| bind | 3 | BSD-2-Clause, BSD-3-Clause | - |
| binutils | 1 | MIPS | - |
| bmon | 37 | - | - |
| bpftrace | 6 | MIT | - |
| cereal | 2 | - | - |
| curl | 2 | ISC | - |
| dropbear | 17 | - | - |
| e2fsprogs | 5 | Kazlib | - |
| erofs-utils | 4 | - | - |
| f2fs-tools | 2 | - | - |
| fio | 2 | BSD-2-Clause | - |
| gdbserver | 2 | MIT | - |
| git | 2 | - | - |
| iftop | 8 | BSD-2-Clause, BSD-4-Clause-Shortened, BSD-4-Clause-UC | - |
| iperf3 | 2 | BSD-2-Clause | - |
| iproute2 | 1 | MIT | MIT (SPDX, pinned): `LICENSE.MIT.txt` |
| iw | 1 | - | - |
| ldns | 8 | ISC, BSD-2-Clause | - |
| libevent | 5 | - | - |
| libpcap | 63 | BSD-2-Clause, BSD-4-Clause, BSD-4-Clause-UC, BSD-4-Clause-Shortened | - |
| libtirpc | 48 | BSD-2-Clause | - |
| libedit | 8 | BSD-2-Clause | - |
| liburcu | 6 | LicenseRef-Boehm-GC | `LICENSES/LicenseRef-Boehm-GC.txt` as `LICENSE.LicenseRef-Boehm-GC.txt` |
| libuv | 7 | BSD-2-Clause, ISC | - |
| lldb-server | 14 | BSD-2-Clause, BSD-3-Clause, ISC, Unicode-DFS-2015 | - |
| llvm | 14 | BSD-2-Clause, BSD-3-Clause, ISC, Unicode-DFS-2015 | - |
| ncdu | 3 | Zlib | - |
| nfs-utils | 3 | BSD-2-Clause, BSD-3-Clause | - |
| nmap | 2 | BSD-4-Clause-UC | - |
| openssl | 7 | BSD-2-Clause, BSD-3-Clause | - |
| perf | 2 | (Apache-2.0 OR MIT) | `LICENSES/preferred/MIT` as `LICENSE.MIT` |
| ripgrep | 3 | BSD-3-Clause | - |
| rizin | 63 | ISC, Zlib, CC-PDDC | - |
| rsync | 1 | PostgreSQL, Zlib | - |
| strace | 3 | BSD-2-Clause, ISC | - |
| tcpdump | 225 | BSD-2-Clause, BSD-4-Clause, BSD-4-Clause-UC, BSD-4-Clause-Shortened, ISC, BSD-4.3RENO | - |
| tmux | 161 | BSD-2-Clause, BSD-3-Clause | - |
| util-linux | 13 | - | musl's `COPYRIGHT` (release 1.2.5, pinned): `LICENSE.musl-COPYRIGHT` |
| vim | 3 | BSD-3-Clause, Spencer-86 | - |
| wireguard-tools | 3 | MIT | MIT (SPDX, pinned): `LICENSE.MIT.txt` |
| zsh | 12 | Spencer-86 | - |
| zstd | 5 | MIT | - |

### Source verification
- Every recipe pins `SHA256` and records in `CHECKSUM_SOURCE` how that value was verified: a detached signature
  with the signer's key fingerprint, or an upstream-published checksum.
- Where upstream publishes neither, the line says so and names what the pin rests on, for example the GitHub
  release asset digest, a signed git tag or commit, the Go checksum database, a distribution's pin of the same file
  (a Debian `.dsc`, Alpine, buildroot, Termux), or only the sha256 recorded at download.
- The fingerprints are repeated per tool below.

## Netfilter

### libmnl 1.0.5
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/libmnl | New. Branch android17-release 9607f96e (2026-02-11), "Initial import of libmnl" 91824f4c (2026-01-29), METADATA libmnl-1.0.5. Android.bp cc_library_shared, no patches |
| Termux packages/libmnl | 1.0.5, no patches (84f916dd, 2025-09-10) |
| LineageOS android_external_libmnl | absent |
| Alpine main/libmnl | 1.0.5 `--enable-static`; musl patch touches examples only |
| buildroot package/libmnl | 1.0.5; patches add a CAN example only |
| OpenWrt package/libs/libmnl | 1.0.5; docs Makefile patch only |
| der-exp/android_external_libmnl | cf6610f8 (2026-09-24): Android.bp + config.h, no source changes |
| CHIZI-0618/AndroidIPsetBuild, akashaProxy/ipset-Android | plain `./configure --host=aarch64-linux-android --enable-static --disable-shared`, no patches |

Chosen approach: `configure_std` with no extra flags, then `make` and `install_lib` into the prefix (static `.a`
and `.pc`). No patches. CHECKSUM_SOURCE: netfilter.org `.sig`, Netfilter Core Team key
`37D964ACC04981C75500FB9BD55D978A8A1420E4` (signed 2022-04-05, key expired 2024-10).

Why: AOSP compiles the same 1.0.5 sources unmodified against bionic. All distro patches touch only examples or
docs. `--enable-static` is required because configure.ac uses `AC_DISABLE_STATIC`.

### libnftnl 1.3.2
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/libnftnl | absent |
| Termux packages/libnftnl | 1.3.2 (dd9a0a8a, 2026-09-01); no patches; `-Wl,-undefined-version` for the shared lib's version script |
| LineageOS | absent |
| Alpine (925c34ed), buildroot (261a30b2), OpenWrt (706052b2) | 1.3.2, no patches |
| der-exp/android_external_libnftnl | 5333a0c3 (2026-09-24); Soong static lib + android/config.h, no source patches |

Chosen approach: `configure_std` with no extra flags, then `install_lib`. No patches. CHECKSUM_SOURCE:
netfilter.org `.sig`, key `8C5F7146A1757A65E2422A94D70D1A666ACF2B21`.

Why: Nothing is missing from bionic at API 29, and der-exp builds it unmodified. Termux's `-undefined-version`
only affects the shared library, which is not built.

### nftables 1.1.7 (nft, with bundled mini-gmp)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/nftables | absent |
| Termux (HEAD e14ba437, 2026-11-08) | absent (only libnftnl and libmnl are packaged) |
| LineageOS android_external_nftables | absent |
| Alpine main/nftables (925c34ed) | 1.1.7-r1; `--with-json --with-cli=readline`, systemd patch only |
| buildroot package/nftables (261a30b2) | 1.1.7; `--with-mini-gmp` without gmp, `--without-cli`, `--without-json`; no patches |
| OpenWrt package/network/utils/nftables (706052b2) | 1.1.7; `--with-mini-gmp --without-cli --disable-man-doc`; no patches |
| der-exp/android_external_nftables | 1.1.7 + bionic patch, last commit c02ce4ce (2026-09-24). Soong build for DerpFest/lineage-23.2, NDK r29 at API 34. The only bionic port found |
| CHIZI-0618 / xireiki AndroidNFtablesBuild | nftables 1.0.6.1 with musl-cross, not bionic; not relevant |

mini-gmp:
- mini-gmp ships inside the nftables tarball (`src/mini-gmp.c`, `include/mini-gmp.h`) and is selected with
  `--with-mini-gmp`.
- buildroot (without gmp) and OpenWrt use it; Alpine uses system gmp.
- der-exp builds it as `libnftables_minigmp` without changes.
- No bionic issue.

Chosen approach:
- `configure_std --with-mini-gmp --without-cli --without-json --without-xtables --disable-man-doc
  --disable-python`, then `make LDFLAGS="$LT_LDFLAGS"`. `LINKAGE=dynamic`: nft resolves host and service names.
  libmnl and libnftnl are linked statically.
- Patch `0001-bionic-headers-funopen.patch`, written for this repo. It touches include/headers.h, src/exthdr.c,
  src/libnftables.c and src/proto.c:
  - Includes bionic `<netinet/ip.h>`/`<netinet/tcp.h>` first, uses the kernel `struct ipv6hdr`, and renames nft's
    `TCP_FLAG_*` enumerators to avoid the clash with `<linux/tcp.h>`.
  - Uses a private glibc-layout `ip6_rthdr0` with `ip6r0_addr[]`.
  - Uses `funopen()` instead of `fopencookie()` (bionic has no `fopencookie()`).
  - Adds `#ifndef` definitions of `IGMP_V1/V2_MEMBERSHIP_REPORT` and `IGMP_V2_LEAVE_GROUP`.
  - Every other change is guarded by `__ANDROID__`.
- CHECKSUM_SOURCE: netfilter.org `.sig`, key `8C5F7146A1757A65E2422A94D70D1A666ACF2B21`.

Why:
- No packaged bionic build of nft exists. The configure flags follow buildroot/OpenWrt: no readline, no jansson,
  no libgmp.
- Compared with der-exp commit b1520ae2ddb3818957d59391d4f7132c309e506e ("bionic compatibility:
  ipv6hdr/ip_auth_hdr/TCP_FLAG_*, ip6_rthdr0, IGMP_V*, funopen instead of fopencookie",
  https://github.com/der-exp/android_external_nftables/commit/b1520ae2ddb3818957d59391d4f7132c309e506e), this
  repo's patch fixes the same set of problems in the same four files. It was written independently against the
  autotools build at API 29 and uses `__ANDROID__` guards. der-exp used `__BIONIC__` guards with Soong at API 34.
- `fopencookie()` has no declaration in the NDK r30 headers and no definition in `libc.a` (checked with grep
  and nm), as the survey recorded; the patch therefore uses `funopen()` unconditionally on `__ANDROID__`.
- `getprotobyname_r`/`getservbyport_r` are already handled upstream through `AC_CHECK_DECLS`.
- The survey recommended a static build. The recipe links dynamically because of the DNS rule.

### ipset 7.24
Sources checked:
| Source | Observed |
|---|---|
| AOSP, LineageOS | absent |
| Termux root-packages/ipset | 7.24 (796d6d77, 2025-09-21); `--with-kmod=no`, `-Wl,--undefined-version`, no patches |
| Alpine main/ipset | 7.24; basename-include.patch (`<libgen.h>`), symlink.patch |
| buildroot package/ipset | 7.24; `--with-kmod=no`, no patches |
| OpenWrt package/network/utils/ipset | 7.24; libgen.h patch |
| CHIZI-0618/AndroidIPsetBuild | 48e056df (2025-07-31); GitHub Actions, NDK r27c, API 30, static, no patches |
| akashaProxy/ipset-Android | 492f07f4 (2025-10-14); NDK r26b, API 33, dynamic, ships libmnl.so |
| nikakvo/ipset_arm64 | found by search (pushed 2026-11-01); not evaluated |

Chosen approach: `configure_std --with-kmod=no`, then `make LDFLAGS="$LT_LDFLAGS"`. `LINKAGE=dynamic`: it resolves
host names with `gethostbyname2`. libmnl is static. No patches. CHECKSUM_SOURCE: no upstream signature for 7.24
(ipset.netfilter.org was unreachable at pin time), and upstream publishes only a sha512, so the sha512 was
cross-checked against Alpine aports 3.24-stable main/ipset/APKBUILD.

Why: 7.24 already includes `<libgen.h>`, so the Alpine/OpenWrt basename patch is obsolete. Set-type modules
(dlopen) are off by default, so every set type is compiled in. The version-script issue only applies to the
shared lib.

### libnfnetlink 1.0.2
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/libnfnetlink | a376eb32 (2021-06-02); Android.bp cc_library_shared, no Android source patches |
| Termux root-packages/libnfnetlink | 1.0.2 (7ee69d5c, 2025-09-21); fix-libnetfilter-queue.patch (include guard `_NFNETLINK_H` -> `_UAPI_NFNETLINK_H`) |
| LineageOS | stale (cm-13.0 / lineage-15.0 staging) |
| Alpine, buildroot, OpenWrt | 1.0.2, no patches |

Chosen approach: `configure_std`, `install_lib`. No patches. CHECKSUM_SOURCE: netfilter.org `.sig`, key
`37D964ACC04981C75500FB9BD55D978A8A1420E4` (signed 2022-04-05, key expired 2024-10).

Why: Termux's guard patch is only needed when one translation unit includes both the kernel
`<linux/netfilter/nfnetlink.h>` and libnfnetlink's private copy. That happens with libnetfilter_queue, not on the
conntrack path (checked by grep).

### libnetfilter_conntrack 1.1.1
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/libnetfilter_conntrack | 683fe2e7 (2024-11-21); old version (imported 2017); no bionic source patches |
| Termux | absent |
| LineageOS | stale (lineage-15.0, 771a11ba) |
| Alpine | 1.1.1 `--enable-static`, no patches |
| buildroot | 1.0.9 + upstream commit 21ee35dd (`<netinet/in.h>` before kernel ICMP headers, musl) |
| OpenWrt | 1.1.1, no patches |

Chosen approach: `configure_std`, `install_lib`. No patches. CHECKSUM_SOURCE: netfilter.org `.sig`, key
`8C5F7146A1757A65E2422A94D70D1A666ACF2B21`.

Why: buildroot's musl fix is already in 1.1.1, AOSP builds an older version unmodified, and nothing is missing at
API 29.

### libnetfilter_cttimeout 1.0.1 and libnetfilter_cthelper 1.0.1 (libraries for nfct)
Sources checked:
| Source | Observed |
|---|---|
| Other distributions | not surveyed separately: small autotools libraries of the same family as libnetfilter_conntrack (built here the same way) |
| netfilter.org | 1.0.1 is the latest release of both (directory listings, 2026-11-08) |

Chosen approach: `configure_std`, `make`, `install_lib` (static archives + `.pc`), the same as
libnetfilter_conntrack. No patches. CHECKSUM_SOURCE: netfilter.org `.sig`, key
`37D964ACC04981C75500FB9BD55D978A8A1420E4` (the older Netfilter Core Team key that signed both 1.0.1 releases;
gpg reports it expired, the signatures are good).

Why: nfct's `timeout` and `helper` subsystems are built only with these libraries; Alpine's nfct has both.

### conntrack-tools 1.4.9 (conntrack, nfct)
Sources checked:
| Source | Observed |
|---|---|
| AOSP, Termux, LineageOS | absent |
| Alpine main/conntrack-tools | 1.4.9; `-D_GNU_SOURCE` + libtirpc, cthelper/cttimeout on; no patches |
| buildroot | 1.4.8; no patches |
| OpenWrt packages net/conntrack-tools (7eef26d5, 2026-11-07) | 1.4.8; `--with-libtirpc`; no patches |
| GitHub search "conntrack android ndk" | nothing found (rate-limited) |

Chosen approach:
- `ac_cv_header_rpc_rpc_msg_h=yes LIBNETFILTER_QUEUE_CFLAGS=" " LIBNETFILTER_QUEUE_LIBS=" " configure_std
  --enable-cthelper --enable-cttimeout --disable-systemd`.
- `make -C extensions`, then `make -C src conntrack nfct LDFLAGS="$LT_LDFLAGS"`. conntrackd is not built.
- Static: neither tool does name resolution. libmnl, libnfnetlink, libnetfilter_conntrack, libnetfilter_cttimeout
  and libnetfilter_cthelper are linked in.
- No patches. CHECKSUM_SOURCE: netfilter.org `.sig`, key `8C5F7146A1757A65E2422A94D70D1A666ACF2B21`.

Why:
- configure.ac line 52 checks `rpc/rpc_msg.h` unconditionally and otherwise requires libtirpc. Bionic has no
  `<rpc/>`, and RPC is used only by conntrackd's cthelper RPC helper, which is not built.
- `--enable-cthelper` also requires libnetfilter_queue, which only conntrackd links; presetting both
  `LIBNETFILTER_QUEUE_*` variables skips that pkg-config probe instead of building an unused library.
- nfct (v2.1): `timeout` and `helper` subsystems as in Alpine. `nfct helper add` looks for conntrackd's
  userspace helper objects with `dlopen()`; they are not shipped (v1's Alpine nfct shipped none either), and in
  the static binary `dlopen()` is the NDK libdl.a stub, so that one command reports the helper as not found.
  `nfct timeout ...` and `nfct helper list/get/delete/flush` are pure netlink.

## WireGuard and iproute2

### wireguard-tools 1.0.20260223 (wg, wg-quick)
Sources checked:
| Source | Observed |
|---|---|
| AOSP, LineageOS | absent |
| Termux packages/wireguard-tools | 1.0.20260223 (29174fae, 2026-09-27); `make -C src WITH_WGQUICK=no`, then compiles `src/wg-quick/android.c` with `-DWG_CONFIG_SEARCH_PATHS=...` and installs it as `wg-quick` (android.c.patch is for wg-quick only) |
| Alpine | 1.0.20260223; `make -C src`; wg-quick patch only |
| buildroot, OpenWrt | 1.0.20260223, `make -C src`, no patches |
| Upstream | ships src/wg-quick/android.c (the Android wg-quick: "a shell script written in C"); wireguard-android builds the same file as libwg-quick.so for its root/kernel backend |

Chosen approach: `make -C src wg PLATFORM=linux`; then `wg-quick` = `$CC $CFLAGS $CPPFLAGS -std=gnu11 -D_GNU_SOURCE -o wg-quick
src/wg-quick/android.c $LDFLAGS -ldl` with upstream's default config search paths (`/data/misc/wireguard`,
`/data/data/com.wireguard.android/files`). `LINKAGE=dynamic`: wg resolves endpoint host names with
`getaddrinfo`, and wg-quick `dlopen()`s `libbinder_ndk.so`. No patches. CHECKSUM_SOURCE: cgit signed snapshot
`.asc` over the uncompressed tar, Jason A. Donenfeld key `AB9942E6D4A4CFC3412620A749FC7012A5DE03AE`. The same
sha256 appears in the signed announcement (lists.zx2c4.com 2026-February/009514).

Why: wg has its own netlink code and no external libs. genkey falls back to `syscall(__NR_getrandom)` on bionic.
wg-quick (v2.1, for parity with awg-quick) is the upstream Android variant, not linux.bash: it needs no bash,
runs `ip`, `iptables`/`ip6tables`, `ndc` and `wg` through `system()`/`popen()` (PATH, so the stock Android `ip`
and the module's `wg` wrapper), and sets the tunnel's DNS through the netd DnsResolver binder service. Checked
against AOSP main for Android 15-17 (2026-11-08):
- packages/modules/DnsResolver `binder/android/net/IDnsResolver.aidl`: `setResolverConfiguration` is method 2 and
  `createNetworkCache` method 7, which are the transaction codes android.c uses (`FIRST_CALL_TRANSACTION + 2/+7`);
  `ResolverParamsParcel` fields 1-12 are in the order android.c writes them (later fields keep their defaults).
- system/netd `server/NdcDispatcher.cpp`: `network create <id> vpn <secure>`, `network interface add`,
  `network users add`, `network route add`, `network destroy`, `interface setcfg`, `interface setmtu`,
  `interface ipv6 <if> enable` all exist; `resolver setnetdns` does not, but android.c uses it only when
  `libbinder_ndk.so` cannot be loaded (never on Android 10+). `server/Android.bp` still builds `ndc`.
- The wg-quick for `wg` and the awg-quick for `awg` are separate programs of their own tools (awg-quick has
  AmneziaWG's userspace fallback, amneziawg-go, which is not shipped, and the module's kernel-link-type patch; see
  amneziawg-tools).

### amneziawg-tools 3.1.20260812 (awg, awg-quick)
Sources checked:
| Source | Observed |
|---|---|
| Upstream github.com/amnezia-vpn/amneziawg-tools tag v3.1.20260812 (commit ee0f0a9a) | fork of wireguard-tools: `src/` with `WG_GENL_NAME "amneziawg"`, `make -C src` builds `wg` installed as `awg`; Android wg-quick is `src/wg-quick/android.c` (C, not bash), renamed to `awg`/`amneziawg`/`org.amnezia.awg` |
| amnezia-vpn/amneziawg-openwrt amneziawg-tools/Makefile | v1.0.20240213; `make -C src PLATFORM=linux`, installs `src/wg` as `/usr/bin/awg`; no wg-quick |
| AOSP, LineageOS, Termux (packages/amneziawg-tools), OpenWrt openwrt/packages | absent |
| Alpine community/amneziawg-tools | not read (gitlab raw returned HTTP 403 to the survey) |

Chosen approach:
- `make -C src wg PLATFORM=linux`, installed as `awg`; `awg-quick` = `src/wg-quick/android.c` compiled like
  wg-quick above (default search paths `/data/misc/amneziawg`, `/data/data/org.amnezia.awg/files`).
- `LINKAGE=dynamic` (endpoint `getaddrinfo`; `dlopen("libbinder_ndk.so")`).
- `ndk/patches/amneziawg-tools/0001-awg-quick-prefer-kernel-module.patch`: upstream android.c runs userspace
  `amneziawg-go` whenever the config has any AmneziaWG parameter (Jc, Jmin, Jmax, S1-S4, H1-H4, I1-I5), and only
  plain configs use `ip link add <if> type amneziawg`. The patch tries the kernel link type first and falls back
  to amneziawg-go only when that fails and `/sys/module/amneziawg` is absent, which is what upstream's own
  `linux.bash` `add_if()` does. Without it a kernel with built-in AmneziaWG would never be
  used for obfuscated configs, and amneziawg-go is not shipped.
- CHECKSUM_SOURCE: no signed tarball or published checksum upstream; the GitHub tag archive for v3.1.20260812
  (tag ref resolved to commit `ee0f0a9aa34ff0a0da4b3433b9512781cfe02843` via the GitHub API) is pinned by sha256.

Why: upstream ships no `src/wg-quick/android.bash` at this tag. The Android
variant is `android.c` (also in wireguard-tools), which needs neither bash nor ip-ng: it calls the stock `ip`,
`iptables`, `ndc` and the module's `awg`. Notes: it calls `awg` by name, so it needs the `awg` wrapper under that
name (not renamed to `awg-ng`); it re-executes itself through `su -p -c` when not root.

### iproute2 7.3.0 (ip, tc, ss, bridge)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/iproute2 | c6cfbd7d (2025-03-26), METADATA v4.14.1 (stale). Android.bp: `-DNO_SHARED_LIBS`, `-Dstrdupa(__S)=...`, `-fcommon`, generated static-syms.h |
| Termux packages/iproute2 | 7.3.0, commit e187f140fbaf3539de31549c1fed8211a2ac94d2 (2026-11-01). 6 patches; dynamic with libandroid-glob/libandroid-support |
| LineageOS | stale (cm-14.1 / lineage-15.0 staging) |
| Alpine | 7.3.0, no patches |
| buildroot | 7.3.0; `--libbpf_force`, `SHARED_LIBS=n` when static |
| OpenWrt | 7.3.0; 17 patches (optional deps, tiny variants) |
| fulvius31/ip-neigh-sdk30 | reimplements `ip neigh` only; not relevant |

Chosen approach:
- `./configure --prefix=/usr --libbpf_force off --color auto`, then remove `HAVE_ELF`, `HAVE_SELINUX`, `HAVE_CAP`,
  `HAVE_BERKELEY_DB` and `HAVE_TIRPC` from config.mk.
- `make SUBDIRS="lib ip tc misc bridge genl devlink" SHARED_LIBS=n CCOPTS="$CFLAGS" LDFLAGS="$LDFLAGS"`.
- `LINKAGE=dynamic`: ip, ss and the others resolve names. libmnl is static.
- `SHARED_LIBS=n` makes upstream generate `static-syms.h`, so link types, qdiscs, filters and actions are linked in
  instead of being looked up with `dlopen(NULL)`/`dlsym`.
- Patch `0001-bionic-compat-from-termux.patch`, adapted from Termux `in_addr_t`, `IN6_IS_ADDR_UNSPECIFIED`, `rindex`
  and `strdupa` patches at e187f140 and rebased to 7.3.0:
  - `in_addr_t` typedef in include/uapi/linux/in6.h, because iproute2's uapi copy shadows bionic's.
  - An array-based `IN6_IS_ADDR_UNSPECIFIED` in lib/utils.c.
  - `index`/`rindex` -> `strchr`/`strrchr` in tc/m_ct.c and tc/f_flower.c.
  - A `strdupa` definition via `alloca` in bridge/vni.c, ip/iplink_bond.c, ip/iproute_lwtunnel.c,
    lib/bpf_legacy.c and lib/color.c.
  - Two parts written for this repo: a termios-based `getpass()` in ip/ipseg6.c (Termux gets it from its patched
    NDK sysroot, ndk-patches/30/unistd.h.patch, via libandroid-support), and a rename of `bpf()` in
    include/bpf_util.h to avoid a duplicate symbol with bionic's undeclared `libc.a` stub.
- CHECKSUM_SOURCE: kernel.org `.sign` over the uncompressed tar (Stephen Hemminger key
  `110B8614708F62B83DD19F23F028172EC6AEB2B3`) and `sha256sums.asc` (kernel.org checksum autosigner
  `B8868C80BA62A1FFFAF5FDA9632D3A06589DA6B1`).

Why:
- Termux's `sethostent.patch` (API < 28 only) and libandroid-glob (`glob` since API 28) are not needed at 29.
  Termux's `Makefile.patch` only moves paths into the Termux prefix.
- The survey judged `in_addr_t.patch` "likely obsolete, try without". The recipe keeps it, because the uapi
  `in6.h` shadowing is real (see the patch header).
- The survey proposed strdupa as an AOSP-style `-D` flag. The recipe uses the patch form instead.
- `SUBDIRS` is restricted so netem's host tools are not built with the cross compiler.

## Packet capture

### libpcap 1.11.1
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/libpcap | dd978ad5 (2025-01-13) "Upgrade libpcap to libpcap-1.10.5"; `sdk_version: "29"`; checked-in config.h; only Android addition is pcap-netfilter-linux-android.c (for netd) |
| Termux packages/libpcap (e14ba437) | 1.11.0; `--with-pcap=linux --without-libnl`; fix-path-etc-ethers.patch (prefix only) |
| LineageOS | stale (cm-12.0-caf, cm-14.0 staging) |
| Alpine (925c34ed), buildroot (261a30b2) | 1.11.0, no patches |
| OpenWrt (706052b2) | 1.10.7 (CMake); patches not bionic-related |
| GitHub alvisisme/android-tcpdump, eakteam/tcpdump-android | stale (2022, 2018), not used |

Chosen approach: `configure_std --with-pcap=linux --without-libnl --disable-dbus --disable-rdma --disable-bluetooth
--disable-usb --disable-netmap --disable-remote`, then `install_lib` (1.11 removed the DPDK backend and its
`--without-dpdk` option). bison and flex come from the container. No patches. CHECKSUM_SOURCE: tcpdump.org `.sig`,
The Tcpdump Group key `1F166A5742ABB9E0249A8D30E089DEF1D9C15D0D`. tcpdump.org publishes no sha256. The notice
list follows 1.11: `arcnet.h`, `atmuni31.h`, `nlpid.h` and `sunatmpos.h` were folded into `gencode.c`/`gencode.h`;
`no_sanitize.h` is new; `pcap-new.c` is now always compiled (with `--disable-remote` it defines stub `pcap_open`,
`pcap_findalldevs_ex` and `pcap_setsampling`) and includes `pcap-rpcap.h`, `rpcap-protocol.h` and `sockutils.h`.
tcpdump's configure finds those stubs, so its remote-capture options exist and fail at run time with "pcap_open()
is not supported".

Why: 1.11.1 is the "stable" release on tcpdump.org (2026-11-24), and 1.11.x is the only maintained series there;
1.10.x became unmaintained in November 2026. Termux, Alpine and buildroot already shipped 1.11.0. The public API
change from 1.10.x is additive for Linux. AOSP builds unmodified upstream 1.10.x at API 29. Termux's ethers path
patch is prefix-only.

### tcpdump 4.99.7
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/tcpdump | f27d554c (2025-01-13) "Upgrade tcpdump to tcpdump-4.99.5"; BoringSSL for ESP; no Android source patches |
| Termux root-packages/tcpdump (e14ba437) | 4.99.7; `ac_cv_linux_vers=3.4` (obsolete in 4.99.7); configure.patch is prefix-only |
| LineageOS | stale |
| Alpine (CMake), buildroot, OpenWrt | 4.99.7; OpenWrt `--without-cap-ng --without-crypto`; no bionic patches |
| GitHub android-tcpdump repos | unmaintained, not used |

Chosen approach: `configure_std --without-crypto --without-cap-ng --without-smi --disable-local-libpcap`, then
`make`. `LINKAGE=dynamic` so that reverse lookups without `-n` (`gethostbyaddr`) reach netd. libpcap is static.
No patches. CHECKSUM_SOURCE: tcpdump.org `.sig`, key `1F166A5742ABB9E0249A8D30E089DEF1D9C15D0D`.

Why: libcrypto is only needed for ESP decryption, and Android has no libcap-ng. The survey found static
acceptable for capture (numeric output after a failed lookup [I]). The recipe follows the DNS rule instead so
that name output works. The survey also listed `--disable-smb`, which the recipe does not pass.

## TLS and HTTP

### mbedtls 3.6.8
Pinned at 3.6.8, the 3.6 LTS security release (CVE-2026-115490: a TLS client could complete a TLS 1.3 handshake
without secret keying material); build options unchanged from 3.6.7, at which the sources below were surveyed.
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/mbedtls | cabda535 (2024-12-19), v3.5.2; no Android source patches |
| Termux packages/mbedtls (e14ba437) | 3.6.7; shared; enables `MBEDTLS_THREADING_C/PTHREAD`; CMake install-dir patch only |
| Alpine | 4.1.1 |
| buildroot, OpenWrt | 3.6.7; buildroot static via `-DUSE_STATIC_MBEDTLS_LIBRARY=ON`; OpenWrt patches not relevant to clang/aarch64 |
| LineageOS | absent |

Chosen approach:
- CMake/Ninja with the NDK `android.toolchain.cmake`: `-DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-$API
  -DCMAKE_BUILD_TYPE=Release -DENABLE_TESTING=OFF -DENABLE_PROGRAMS=OFF -DUSE_SHARED_MBEDTLS_LIBRARY=OFF
  -DUSE_STATIC_MBEDTLS_LIBRARY=ON -DMBEDTLS_FATAL_WARNINGS=OFF`.
- Installed into the prefix with the `.pc` prefix rewritten.
- Default `mbedtls_config.h`: `MBEDTLS_FS_IO` is on, which `--capath` needs. No patches.
- CHECKSUM_SOURCE: sha256 published in the GitHub release (`mbedtls-3.6.8-sha256sum.txt`).

Why:
- 3.6 is the LTS branch. With 4.x, crypto moves to TF-PSA-Crypto, and the survey did not verify that curl 8.23's
  `-lmbedtls -lmbedx509 -lmbedcrypto` link line still works with it.
- The survey suggested setting `MBEDTLS_THREADING_C/PTHREAD` as Termux and buildroot do. The recipe keeps the
  default config, since curl does not share an mbedTLS context across threads [I].

### cacert 2026-12-03 (Mozilla CA bundle)
Sources checked:
| Source | Observed |
|---|---|
| curl.se/ca/cacert.pem | "Certificate data from Mozilla as of: Thu Dec  3 04:12:02 2026 GMT"; `cacert.pem.sha256` published |
| Termux packages/ca-certificates (e14ba437) | 1:2026.11.05 from https://curl.se/ca/cacert-2026-11-05.pem, same sha256 as the pin of that date |
| AOSP platform/system/ca-certificates (45c7f199, 2025-02-10) | Android's own store, 149 `subject_hash_old` files |
| AOSP external/conscrypt apex/ca-certificates | `cacerts_apex`; Conscrypt prefers /apex/com.android.conscrypt/cacerts |

Chosen approach: download the immutable dated copy https://curl.se/ca/cacert-2026-12-03.pem (sha256
`e356a521...f2f12`) and install it as `data/cacert.pem`. stage.py places it at `$ALTDIR/etc/ssl/cert.pem`
(module `system/etc/android-linux-tools/etc/ssl/cert.pem`).
CHECKSUM_SOURCE: https://curl.se/ca/cacert.pem.sha256 (the same file as cacert.pem on 2026-12-19).
Licence text: the bundle has no licence file, so the recipe fetches the MPL-2.0 text from SPDX license-list-data
by commit (tag v3.29.0 = 31ba1a50e5397e00a304dbadc76531740e89ee48, `text/MPL-2.0.txt`, sha256 `66a3107d...d5172`
recorded at pin time; mozilla.org's index.txt is the same text except trailing spaces but is not versioned) and
ships it as `share/licenses/ndk/cacert/LICENSE.MPL-2.0.txt`.

Why: the Mozilla bundle does not depend on the device. The Android store reflects the device's trust settings,
but user-disabled CAs are not honoured by a plain capath read [I]. Shipping both gives a working default on every
Android version.

### curl 8.24.0
Pinned at 8.24.0, which fixes CVE-2026-111954 (use after free when a transfer follows a failed redirect on the same
handle) and the other CVEs that affect 8.23.0; the configure options the recipe passes and the licence identifiers
are unchanged from 8.23.0, at which the sources below were surveyed.
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/curl | e9292a2a (2025-03-26) curl 8.12.1; BoringSSL, `--with-ca-path=/system/etc/security/cacerts`, shared libs; local-configure.patch |
| Termux packages/libcurl (e14ba437) | 8.23.0; OpenSSL + nghttp2/3 + ngtcp2 + libssh2; `--disable-ares`; `ac_cv_func_getpwuid=yes` (Termux toolchain issue #15889); no source patches |
| LineageOS | stale (lineage-16.0, 2019) |
| Alpine | 8.23.0; OpenSSL, c-ares |
| buildroot | 8.23.0; `--with-mbedtls=` option; no patches |
| OpenWrt packages net/curl (7eef26d5) | 8.23.0; `--disable-ares --without-ca-path --with-ca-bundle=`; mbedTLS selectable |
| curl docs/INSTALL.md "# Android" (curl-8_23_0) | NDK `aarch64-linux-android29-clang`, `--host aarch64-linux-android --disable-shared` |
| GitHub static-curl projects | musl/Linux, not Android; not used |

Chosen approach:
- `configure_std --with-mbedtls=$DEPROOT --with-zlib --without-libpsl --without-libidn2 --without-nghttp2
  --without-brotli --without-zstd --without-libssh2 --disable-ldap --disable-ldaps
  --enable-threaded-resolver --disable-ares --disable-manual --disable-docs
  --with-ca-bundle=/system/etc/android-linux-tools/etc/ssl/cert.pem --without-ca-path --without-ca-fallback`
  (v2.1: `/data/adb/modules/android-linux-tools/etc/ssl/cert.pem`, unreadable for non-root users).
- `make LDFLAGS="$LT_LDFLAGS"`.
- `LINKAGE=dynamic`: system `libc.so`/`libm.so`/`libdl.so` plus the system `libz.so`; mbedTLS static.
- No patches.
- CHECKSUM_SOURCE: `.asc`, Daniel Stenberg key `27EDEAF22F3ABCEB50DB9A125CC908FDB71E12C2`.

Why:
- Without c-ares, the threaded resolver calls the system `getaddrinfo()`, so DNS works only through netd, which
  rules out static.
- mbedTLS loads Android's hash-named CA files, which OpenSSL 3 cannot. The wrapper adds the system store
  (see the CA store section).
- The survey proposed `--with-ca-path=/system/etc/security/cacerts --with-ca-embed=` and the `.tar.gz` (the only
  file with a curl.se-published sha256). The recipe uses a compiled-in bundle path plus the wrapper, and the
  `.tar.xz` verified by its `.asc`; Termux, buildroot and OpenWrt pin the same xz sha256.

## DNS

### ldns 1.9.2 (drill)
Sources checked:
| Source | Observed |
|---|---|
| AOSP, LineageOS, buildroot | absent |
| Termux packages/ldns (e14ba437) | 1.9.2; `--with-ssl --disable-gost --with-drill`; fix-hardcoded-paths.patch (resolv.conf/hosts -> $PREFIX); depends on `resolv-conf`, a static `nameserver 8.8.8.8/8.8.4.4` file; no getprop logic |
| Alpine (925c34ed) | 1.9.2 `--with-drill --with-examples --disable-dane-verify` |
| OpenWrt packages libs/ldns (7eef26d5) | 1.9.2 `--with-drill --with-ssl` |
| Upstream github.com/NLnetLabs/ldns | 2867a37d (2026-10-06); no Android nameserver fallback |
| GitHub search "ldns drill android" | no results |

Chosen approach: `configure_std --without-ssl --with-drill --without-examples --without-pyldns --without-pyldnsx
--disable-dane --disable-gost --disable-ecdsa --disable-ed25519 --disable-ed448 --disable-sha2 --disable-dsa`, then
`make LDFLAGS="$LT_LDFLAGS"`. Static. The wrapper adds `@<server>` from `dns-servers` when the user gives none (see
"DNS without resolv.conf"). No patches. CHECKSUM_SOURCE: `.sha256` published by NLnet Labs.

Why:
- drill sends its own UDP/TCP queries and never calls the libc resolver, so the static-netd problem does not
  apply. `@<IP>` needs no resolv.conf.
- Termux's patch only changes prefix paths, and its static public-resolver file was not wanted.
- DNSSEC validation (`-S`, `-k`) needs SSL and is left out. The `-D` DO bit still works.
- The survey also listed `--without-p5-dns-ldns --disable-ldns-config`, which the recipe does not pass.
- The survey's option (b), a source patch reading getprop, was rejected. The server lookup lives in the wrapper.

### libuv 1.53.0 (library for BIND)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/libuv | present (listing of platform/external, 2026-11-08) |
| Termux packages/libuv | 1.53.0; `PLATFORM=android`, `-landroid-spawn`, autogen; patches: io_uring wrappers return ENOSYS on Android, no FICLONE/statx (seccomp) |
| buildroot, OpenWrt, Alpine | shared library builds [U] |

Chosen approach: CMake with the NDK toolchain file (as for mbedtls), `-DLIBUV_BUILD_SHARED=OFF
-DLIBUV_BUILD_TESTS=OFF -DLIBUV_BUILD_BENCH=OFF -DBUILD_TESTING=OFF`; only `libuv.a` and the headers are kept, plus a written
`libuv.pc` (the static-only install has just `libuv-static.pc`; BIND asks for `libuv`). No patches.
CHECKSUM_SOURCE: `.sign`, Santiago Gimeno key `612F0EAD9401622379DF4402F28C3C8DA33C03BE`.

Why: 1.53.0's `src/unix/linux.c` already returns 0 from `uv__use_io_uring()` for `__ANDROID_API__` ("blocked by
seccomp") and uses statx only from API 30, so Termux's two patches are not needed at API 35. libandroid-spawn
is only needed below API 28 (`posix_spawn`).

### liburcu 0.15.7 (library for BIND)
Sources checked:
| Source | Observed |
|---|---|
| AOSP, LineageOS | absent |
| Termux packages/liburcu | 0.15.7; default configure; disable-tests.patch only |
| OpenWrt, buildroot, Alpine | default configure [U] |

Chosen approach: `configure_std --disable-numa`; only `include/` and `src/` are built and installed. No patches.
Licences: `LICENSES/LGPL-2.1-or-later.txt`, `LICENSES/MIT.txt` and `LICENSES/LicenseRef-Boehm-GC.txt` (the
atomic_ops terms of `include/urcu/uatomic/aarch64.h` and `generic.h`, which the library and BIND compile in), and
`LICENSE.source-notices`: the header lines of the listed MIT and Boehm-GC files.
CHECKSUM_SOURCE: `.asc`, Mathieu Desnoyers key `2A0B4ED915F2D3FA45F5B16217280A9781186ACF` (and the published
`.sha256`).

Why: `include/urcu/syscall-compat.h` already handles `__ANDROID__`. BIND's default flavour (`liburcu`, the
membarrier one) is used; Termux's `--with-liburcu=qsbr` needs `--enable-developer` and a qsbr shutdown patch.

### OpenSSL 3.5.10 (libcrypto/libssl for BIND, nmap, mosh and socat, openssl CLI; dynamic)
Pinned at 3.5.10 (released 2026-12-01), the 3.5 LTS security release (13 Low-severity CVEs, among them
CVE-2026-107493, a use-after-free in PEM_X509_INFO_read_bio_ex); Configure options, `util/mkbuildinf.pl` and the
notice-file headers unchanged from 3.5.9, at which the sources below were surveyed.
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/openssl | removed 2016 (8953c287cf742a22411f75fab28a33772240e44f, deprecation notice); AOSP uses BoringSSL |
| Termux packages/openssl | 3.6.5; `./Configure android-arm64 shared zlib-dynamic no-ssl no-hw no-srp no-tests enable-tls1_3`, `-DNO_SYSLOG`; CLI in the `openssl-tool` subpackage; patches Configurations-15-android.conf, include-crypto-rand.h (commit 6d9ca4360b69878b2f290446359b60b69f8d4c7a) |
| LineageOS | android_external_openssl, branches end at cm-12.1 |
| buildroot package/libopenssl | 3.6.5; CLI only with BR2_PACKAGE_LIBOPENSSL_BIN, else `no-apps` (cdd3776b) |
| OpenWrt package/libs/openssl | 3.5.9-r2, PKG_HASH equals the published SHA256; CLI in `openssl-util` (3d5a743f1f0cb77aed8ed63b2f9aa75700b4322c) |
| Alpine main/openssl | 3.5.9, `--openssldir=/etc/ssl` (2ad69f6f) |
| Nix | `openssl = openssl_3_5` = 3.5.9; static: `no-shared no-module no-ct` (10c2208b) |
| Upstream | 3.5 is the current LTS branch (3.5.9 released 2026-09-29) |

Chosen approach: `LINKAGE=dynamic`. `ANDROID_NDK_ROOT=/opt/ndk ./Configure android-arm64 -D__ANDROID_API__=35
--prefix=/usr --libdir=lib --openssldir=/system/etc/android-linux-tools/etc/ssl no-shared no-module no-engine
no-dso no-tests no-docs no-ssl3 no-comp $CFLAGS -Wl,--gc-sections -Wl,--build-id=sha1`, `make build_libs`,
`make build_programs` (the `openssl` CLI), `make install_dev`. `crypto/buildinf.h` is regenerated with
`util/mkbuildinf.pl` and a fixed compiler description, because the generated one embeds the whole compiler command
line including the `-ffile-prefix-map` build paths (reproducibility and the host-path check). The module ships
`ndk/module/openssl.cnf` (MIT, written for this module) as `$ALTDIR/etc/ssl/openssl.cnf`: `[req]` defaults
(distinguished_name, v3_ca/v3_req extensions) for `openssl req`. No patches. CHECKSUM_SOURCE: `.asc`, OpenSSL key
`C46ED3F2CBEFDA1FDAADA44264ED7B1DCCE71CB2` (and the published `.sha256`).

Why: BIND 9.20 requires OpenSSL (>= 1.1.1) for its crypto (DNSSEC, TSIG, DoT) and cannot use mbedTLS, which curl
keeps; nmap's SSL scripts and service detection use it too. LTS 3.5 instead of 3.6. `--openssldir` makes the
module's Mozilla bundle (`$ALTDIR/etc/ssl/cert.pem`) the default CA file (`dig +tls`, `openssl s_client`
verification) and `openssl.cnf` there the default configuration. The CLI is dynamic because `s_client`, `s_time`
and friends resolve host names. v2.3 used `no-apps no-ui-console`; the CLI needs the apps, and `ui-console` gives
it passphrase prompts on the terminal.

### BIND 9.20.32 (dig, host)
Sources checked:
| Source | Observed |
|---|---|
| AOSP, LineageOS | absent (platform/external has no bind; LineageOS android_external_bind 404) |
| Termux packages/dnsutils (master, 2026-11-08) | 9.20.30, dynamic shared BIND libs; `--disable-static --with-json-c --with-libxml2 --with-liburcu=qsbr --enable-developer`, attribute cache answers, `-DRESOLV_CONF=$PREFIX/etc/resolv.conf`, `-landroid-glob`, libtool soname fix; patches: delv RESOLV_CONF, socklen_t cast in lib/dns/resconf.c, qsbr shutdown deadlock |
| buildroot package/bind/bind.mk | 9.20.30 `--without-cmocka --without-lmdb --disable-doh --disable-static --with-openssl`; `depends on !BR2_STATIC_LIBS` |
| OpenWrt packages net/bind | 9.20.30 `--disable-geoip --with-openssl --without-lmdb --without-readline`, doh/jemalloc/gssapi toggles; deps libuv, liburcu |
| Nix pkgs/by-name/bi/bind | 9.20.30 `--without-lmdb --enable-dnstap --with-libidn2`; dont-keep-configure-flags.patch |
| Alpine main/bind | 9.20.30, shared (v1 bind-tools); APKBUILD not re-read (HTTP 403) |
| ISC GitLab bind9 tag v9.20.32 | configure.ac, bin/dig/dighost.c, lib/dns/resconf.c read |

Chosen approach:
- Deps: libuv, liburcu, openssl, libcap (static archives; configure requires libcap on `*-linux*`; the libcap
  recipe has no `.pc`, so `LIBCAP_CFLAGS=" " LIBCAP_LIBS=-lcap`).
- `configure_std --disable-doh --without-libnghttp2 --without-jemalloc --without-libxml2 --without-json-c
  --without-lmdb --without-gssapi --without-libidn2 --without-readline --without-zlib --disable-geoip
  --without-cmocka --disable-dnstap --disable-tracing --disable-fips-mode --disable-chroot`;
  `make -C lib`; `make -C bin/dig dig host nslookup`; since v2.6 also `make bind.keys.h`, `make -C bin/delv delv` and
  `make -C bin/nsupdate nsupdate` (see "More programs of recipes that already existed").
- `LINKAGE=dynamic`: PIEs against the system libc/libm/libdl only; libisc/libdns/libisccfg and all deps static.
- Patches: `0001-configure-allow-static-libraries.patch` removes configure's refusal of `--enable-static`
  outside `--enable-developer` (named loses dlopen() plugins; dig/host load none, and they stay PIE with RELRO);
  `0002-dighost-android-dns-servers.patch` (`ALT_DNS_SERVERS`, see "DNS without resolv.conf");
  `0003-resconf-android-dns-servers.patch` (since v2.6, for delv and nsupdate).
- CHECKSUM_SOURCE: `.asc`, ISC code-signing key (Michal Nowak) `D99CCEAF879747014F038D63182E23579462EFAA`.

Why:
- v2.0 left dig/host on Alpine because configure refuses static builds and a shared build would need
  `$MODDIR/lib` + RUNPATH. Static archives inside a dynamic PIE avoid both and keep the module's linkage rule.
- DoH is off (no nghttp2); `+tls` (DoT) works with OpenSSL. No IDN, no readline (nslookup was not shipped before v2.6, see "More programs of recipes that already existed").
- Termux's socklen_t and qsbr patches are not needed: the build compiled without the cast at API 35, and the
  qsbr flavour is not used. Its RESOLV_CONF change is replaced by the ALT_DNS_SERVERS fallback, so no
  resolv.conf with public resolvers is shipped.
- Cost: dig and host are about 8 MB each (each carries libisc/libdns/libisccfg and libcrypto/libssl). v1 shipped a
  133 KB Alpine dig plus 3.2 MB of shared bind-libs and the shared libcrypto/libssl/libuv/liburcu.

## Diagnostics

### ncurses 6.6 (library for bash, bmon, gptfdisk, htop, iftop, less, libedit, mosh, mtr, nano, ncdu, nethogs, tmux, vim and zsh)
Sources checked: no separate survey note. mtr.md records that Termux mtr depends on Termux's ncurses package, and
that the NDK has no ncurses.

Chosen approach:
- A host `tic` is built from the same source (gcc). It compiles a fixed list of terminfo entries into
  `data/terminfo`, which ships as `$ALTDIR/share/terminfo` (every file tic writes, so the aliases of these
  entries too). The list: xterm, xterm-256color, xterm-color, screen, screen-256color, tmux, tmux-256color, linux,
  vt100, vt220, dumb, ansi, rxvt, and since v2.9-r12 alacritty, foot, kitty, ghostty, st-256color,
  konsole-256color, gnome-256color, putty-256color, iterm2, wezterm, tmux-direct and screen.xterm-256color. The
  build stops when terminfo.src lacks a listed name (`tic -e` skips it silently).
- Target library flags: `configure_std --without-shared --with-normal --without-debug --without-ada --without-cxx
  --without-cxx-binding --without-tests --without-progs --without-manpages --enable-widec --enable-pc-files
  --with-pkg-config-libdir=/usr/lib/pkgconfig --with-build-cc=gcc --with-default-terminfo-dir=/system/etc/android-linux-tools/share/terminfo
  --with-terminfo-dirs=/system/etc/android-linux-tools/share/terminfo:/system/etc/terminfo --disable-termcap --disable-db-install
  --without-gpm --disable-stripping`.
- Only include/, ncurses/ and misc/ (`install.libs`: `ncurses-config` and the `.pc` files) are built and
  installed. Compatibility links are added: `libncurses.a`,
  `libtinfo(w).a`, `ncurses.pc`, and `include/ncurses(w)/`.
- No patches. CHECKSUM_SOURCE: GNU `.sig`, Thomas E. Dickey key `19882D92DDA4C400C22C0D56CC2AF4472167BE03`.

Why: the terminfo search path is the module's own compiled entries first, then `/system/etc/terminfo`, so no
terminal descriptions are compiled into the binary. The v2.9-r12 entries are the TERM values of current terminal
emulators (Termux ships alacritty, foot, kitty, st, gnome and putty too): an ssh or dropbear session from one of
them keeps its TERM, and the ncurses tools stop with "unknown terminal" when the entry is missing. kitty and
Ghostty set TERM=xterm-kitty / xterm-ghostty by default, and ncurses 6.6 terminfo.src has those entries only under
the names kitty and ghostty, so such a session needs `TERM=kitty` / `TERM=ghostty`. rxvt-unicode and
rxvt-unicode-256color were on the list until v2.9-r11 but ncurses 6.6 terminfo.src (the only version the recipe has
pinned) has neither, so the recipe never compiled them. The mtr survey's alternative was built-in fallbacks
(`--with-fallbacks=... --disable-database`) or `--without-ncurses`.

### mtr 0.97 (mtr, mtr-packet)
Sources checked:
| Source | Observed |
|---|---|
| AOSP, LineageOS | absent |
| Termux root-packages/mtr | 0.96 from the GitHub tag archive (sha256 `73e6aef3...`), `--without-gtk`, dep ncurses, `./bootstrap.sh`. Patches: hsearch bundle + hsearch.patch, index_to_strchr.patch, packet.c.patch. Read at commit 5628ffe85dc4a70916543752fe81ad3c1066ea32 |
| Alpine (925c34ed) | 0.96 `--without-gtk` |
| buildroot (261a30b2), OpenWrt (7eef26d5) | 0.95; OpenWrt `--without-jansson ac_cv_lib_cap_cap_set_proc=no` |
| bitwizard.nl | 0.96 tarball re-rolled (the first upload is kept as `mtr-0.96.tar.gz_misses_utils.h`); no checksum or signature published |
| GitHub search "mtr android ndk" | no results |

Chosen approach:
- GitHub tag archive v0.97: write `.tarball-version`, run `./bootstrap.sh`, then `configure_std --without-gtk
  --without-jansson --with-ncurses` with `CPPFLAGS += -DNCURSES_WIDECHAR=1` and `make`. Dependencies: ncurses and
  libcap (declared, so mtr-packet always drops its capabilities after opening the raw sockets).
- `-DNCURSES_WIDECHAR=1`: configure finds the wide library (`libncursesw`, `HAVE_CURSESW`), so 0.97 builds its braille
  graphs (`ui/display.h` `WITH_BRAILLE_DISPLAY`), which call `addwstr`; ncurses 6.6 `curses.h` declares the wide
  functions only with `NCURSES_WIDECHAR`, which it sets from `_XOPEN_SOURCE_EXTENDED` or `_XOPEN_SOURCE >= 500`,
  and bionic defines neither.
- mtr is `LINKAGE=dynamic` (`getaddrinfo`/`getnameinfo`), with ncurses static.
- mtr-packet is relinked with `$LDFLAGS_BASE -static`, because it does no name resolution.
- Patch `0001-index-to-strchr-from-termux.patch`: Termux `index_to_strchr.patch` at 5628ffe8 without its ui/curses.c
  hunk (upstream commit 168316c removed that index() call in 0.97): packet/command.c, ui/cmdpipe.c.
- CHECKSUM_SOURCE: GitHub tag archive, no upstream signature.

Why:
- Bionic (LP64) has no `index()`, so that Termux patch is taken.
- Termux's hsearch patch is not needed (`hcreate`/`hsearch` since API 28).
- Termux's packet.c.patch (no setuid drop, for unprivileged apps) is not wanted in a root module.
- The survey suggested `-Dindex=strchr` instead of the patch, `ac_cv_lib_cap_cap_set_proc=no` (mtr's configure
  probes libcap unconditionally; `--without-libcap` is not an mtr option, so the recipe instead declares libcap as a
  dependency, which the per-recipe sysroot makes deterministic), and `--without-ipinfo`, because ASN lookups use `res_query` with no nameservers in a client
  process [I]. The recipe does not pass `--without-ipinfo`, so `-z`/`-y` are built but are expected not to work [I].

### socat 1.8.1.3
Sources checked:
| Source | Observed |
|---|---|
| AOSP, LineageOS | absent |
| Termux packages/socat (e14ba437) | 1.8.1.3; `--disable-posixmq ac_cv_header_resolv_h=no sc_cv_getprotobynumber_r=`; patches 0001-no-o_append (no rationale, not adopted), 0002 32-bit format specifiers (`!__LP64__` only) |
| Alpine | 1.8.1.3; use-linux-headers.patch (musl) |
| buildroot | 1.8.1.3; termios shift cache vars; patch 0002 only for OpenSSL 4 |
| OpenWrt | 1.8.1.1 |
| GitHub search "socat android ndk" | no results |

Chosen approach: `ac_cv_header_resolv_h=no configure_std --enable-openssl --disable-readline --disable-libwrap
--disable-fips` (`DEPS="openssl"`), a check that `config.h` defines `WITH_OPENSSL`, then `make socat procan filan`. `LINKAGE=dynamic` (`getaddrinfo`). No patches. CHECKSUM_SOURCE:
http://www.dest-unreach.org/socat/download.sha256sum, published by the author. The site is HTTP only, and Termux
and buildroot pin the same values.

Why:
- bionic's `struct __res_state` is opaque and there is no `_res`, so socat's resolver tweak options are dropped
  the same way Termux does it. Lookups still use `getaddrinfo`.
- The survey preferred `--disable-resolve` and also listed `--disable-posixmq` plus the cross-compile cache
  variables (`sc_cv_sys_*_shift`, `ac_cv_have_c99_snprintf`, `ac_cv_have_z_modifier`). The recipe passes none of
  these.
- TLS addresses (since v2.9-r12): the static libssl/libcrypto of the openssl recipe (3.5 LTS). socat's licence
  carries the OpenSSL exception. configure finds `openssl/ssl.h` and links `-lssl -lcrypto` through the private
  sysroot; when either test fails it only warns and builds without OpenSSL, so the recipe checks `config.h`.
  With `verify=1` (the default) and no `cafile`, socat loads OpenSSL's default verify paths, which are the
  module's `$ALTDIR/etc/ssl/cert.pem` (OPENSSLDIR of the openssl recipe).

### iperf3 3.22.2
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/iperf3 | 788fee21 (2024-11-27), version 3.9; `./configure --host=aarch64-linux-android` with `aarch64-linux-android28-clang`, checked-in iperf_config.h |
| Termux packages/iperf3 (e14ba437) | 3.22 from the GitHub tag archive (a different file); patches main_Makefile.in (src only) and the temp dir -> $PREFIX/tmp |
| Alpine, buildroot, OpenWrt | 3.22; buildroot `-D_GNU_SOURCE`; OpenWrt `--without-sctp` |
| davidBar-On/android-iperf3 | maintained (pushed 2026-09-30), ndk-build, NDK r28c, API 28+, vendored sources |
| KnightWhoSayNi/android-iperf | stopped at 3.10.1 (2022) |

Chosen approach: `configure_std --without-openssl --without-sctp`, then `make LDFLAGS="$LT_LDFLAGS"`.
`LINKAGE=dynamic` (`getaddrinfo` for client/server/bind addresses), with libiperf static. No patches.
CHECKSUM_SOURCE: `.sha256` published by ESnet for the downloads.es.net tarball.

Why:
- Upstream already handles Android: `iperf_pthread.c` emulates `pthread_cancel`, flowlabel is guarded, and the
  temp dir is `$TMPDIR` (then `$TEMP`, `$TMP`), else `/data/local/tmp` (`src/iperf_api.c:4974-4985`). The iperf3 wrapper is one of the
  three that give root with `TMPDIR` unset the root-only `/data/local/android-linux-tools/tmp` ("Runtime layout").
- Termux's patches only cover its prefix and examples.
- The survey suggested `CFLAGS=-D_GNU_SOURCE` and `make -C src iperf3`. The recipe uses a plain `make`.

### strace 7.3
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/strace | 3dacaecd (2025-02-03), frozen at 4.25 |
| Termux packages/strace | 7.3 `--with-libdw`, `-Dfputs_unlocked=fputs`, 8 patches. Read at commit bcea3c1434a95a0bbd2a55e8aa8413450b459163 |
| LineageOS | stale (lineage-16.0, 2018) |
| Alpine 7.2, buildroot 7.3, OpenWrt 6.18 | all `--enable-mpers=no` |
| GitHub search "strace android ndk static" | no results |

Chosen approach: `configure_std --enable-mpers=no --disable-gcc-Werror --with-libdw="$DEPROOT/libdw"
libdw_LIBS="-lelf -lz" LDFLAGS="$LDFLAGS -L$DEPROOT/libdw/lib" --without-libunwind --without-libiberty`, then
`make`; `DEPS="elfutils"` (`--with-libdw=DIR` adds `-L DIR/lib` only to `strace_LDFLAGS`, but the
`disable_ptrace*` programs link the same `-ldw` without it, so LDFLAGS carries it). Static, since strace does no DNS. Patch
`0001-bundled-uapi-in-h-bionic-from-termux.patch`: Termux `bundled-linux-include-uapi-linux-in.h.patch` at
bcea3c14, unchanged. It makes the bundled `<linux/in.h>` use bionic's `<bits/in_addr.h>`; without it,
`<arpa/inet.h>` fails with "unknown type name in_addr_t". CHECKSUM_SOURCE: GitHub release `.asc`, Dmitry V. Levin
key `FB3DCD19FF874735E4F61CE64E9FE8522F160EC2`.

Why:
- The bundled uapi headers are kept (the default), so Termux's in.h patch is needed. The survey's first choice,
  `--enable-bundled=no`, is not used.
- `--disable-gcc-Werror` replaces Termux's warning-only patches (sigreturn.c, src-affinity.c).
- Termux's other patches are not needed:
  - `fputs_unlocked` exists since API 28.
  - strace.c (no setreuid) is for non-root apps.
  - The mpers/armv7 configure patches are moot with `--enable-mpers=no`.
  - src-defs.h and xlat-faccessat_flags.h were not needed for this root, non-mpers build (patch header).
- Stack tracing (`-k`/`--stack-trace`, since v2.9-r12) uses libdw of the elfutils recipe, as Termux does:
  `--with-libdw=DIR` makes configure (`m4/st_libdw.m4`) look for `elfutils/libdwfl.h` in `DIR/include` and
  `dwfl_linux_proc_attach` in `-ldw` from `DIR/lib`, with `libdw_LIBS` (`-lelf -lz`, which the static `libdw.a`
  needs) on that link test and on strace's link; a missing libdw stops configure (`--with-libdw` is a demand).

## Phase 2

Survey heads used in the tables below, as observed on 2026-11-08 unless dated otherwise: termux-packages
e14ba437, Alpine aports 925c34ed, buildroot 261a30b2 (2026-11-07), OpenWrt openwrt 706052b2 (2026-11-07), OpenWrt
packages 7eef26d5, TUR 07b737b8, Zackptg5/Cross-Compiled-Binaries-Android 9c14dc3a (2024-03-30, stale).

Linkage follows the cross-cutting rule:
- Dynamic (system `libc.so`/`libm.so`/`libdl.so` only, every third-party library static), because they call the
  libc resolver: rsync, nmap, nping, ncat, iftop, traceroute, arping, tracepath, mount.cifs.
- Fully static: everything else in this part.
- Several surveys planned these tools fully static and named the static-DNS problem as a hypothesis
  (ncat.md, iftop.md, traceroute.md, iputils.md). The cross-cutting section settles it.

Of the post-API-29 functions that the surveys asked to force to `no` by hand (`lchmod`, `memfd_create`,
`copy_file_range`, `preadv2`, `statx`, ...), the generated `CONFIG_SITE` marks those after API 35 (`lchmod`); the
others are declared at API 35 and used. They are mentioned below only where a recipe still passes them explicitly.

### ethtool 7.2 (ethtool-ng)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/ethtool | dace3f5d (2025-03-04), version 6.11. Android.bp builds one cc_binary from the bundled libmnl sources plus `netlink/*.c`, `-DETHTOOL_ENABLE_NETLINK`, `-Wno-*` only, `min_sdk_version: "30"` (tethering APEX). No source patches |
| Termux root-packages/ethtool | 7.2 from a git snapshot + `autoreconf -fi`, dep libmnl, no patches |
| Alpine, buildroot, OpenWrt | 7.2, no patches; buildroot takes its hash from `sha256sums.asc` |
| TUR, osm0sis | absent |

Chosen approach:
- `configure_std --enable-netlink --disable-pretty-dump`, then `make`. Static, linked against the phase-1 libmnl.
- No patches. CHECKSUM_SOURCE: kernel.org `sha256sums.asc`, checksum autosigner key
  `B8868C80BA62A1FFFAF5FDA9632D3A06589DA6B1`.
- ethtool is new in v2. It is always installed as the wrapper `ethtool-ng`.

Why:
- AOSP builds the upstream sources unmodified against bionic, and no distro patches them. A grep of 7.2 for
  bionic-missing calls found nothing.
- Netlink (libmnl) is kept for the newer features. The survey's zero-dependency alternative, `--disable-netlink`
  (ioctl only), was not taken. That ethtool falls back to ioctl on kernels without the netlink ethtool family
  (< 5.6) is [I] in the survey.
- `--disable-pretty-dump` is not from the survey. It leaves out the per-driver register-dump decoders.

### attr 2.6.0 (library) and acl 2.4.0 (getfacl, setfacl)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/acl, platform/external/attr | absent (HTTP 404). Toybox (external/toybox 59a869a8, 2025-03-26) has getfattr/setfattr only |
| Termux packages/libacl 2.4.0, packages/attr 2.6.0 | no patches; attr `--enable-gettext=no` |
| Alpine main/acl, main/attr | 2.3.2 and 2.5.2; attr-basename.patch (musl basename) |
| buildroot | acl 2.4.0, attr 2.6.0; one old-GCC patch each, irrelevant for clang |
| OpenWrt packages utils/acl, utils/attr | 2.4.0 and 2.6.0, no patches |

Chosen approach:
- attr: `configure_std`, then `make libattr.la`. Only the library, its `.pc` and its headers are installed into
  the prefix. getfattr/setfattr are not built.
- acl: `configure_std`, then `make getfacl setfacl LDFLAGS="$LT_LDFLAGS"` (`-all-static`).
- Patch `acl/0001-walk_tree-IFTODT-fallback.patch` is written for this module. bionic's `<dirent.h>` has the
  `DT_*` constants but not `IFTODT()`, so `getfacl`/`setfacl -R` failed to compile. The fallback uses the same
  definition as glibc and musl (`(mode & S_IFMT) >> 12`).
- CHECKSUM_SOURCE for both: savannah `.sig`, key `259B3792B3D6D319212CC4DCD5BF9FEB0313653A`. buildroot and
  OpenWrt pin the same sha256 values.

Why:
- No distro carries a bionic patch, and the survey expected none. That `basename(argv[0])` needs no musl-style
  patch was a hypothesis, and it held at compile time. The missing `IFTODT()` showed up only during the build.
- configure probes `getxattrat` and the related `*xattrat` functions, which bionic lacks, so the libmisc compat
  code is built. That is fine.
- acl 2.4.0 enables `USE_OPENAT2` because the NDK uapi declares `__NR_openat2`. Per the survey (tools/setfacl.c),
  `setfacl -P` with a directory component fails with ENOSYS on kernels < 5.6, and the other build path fails the
  same way.

### libcap 2.78 (capsh, getpcaps)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/libcap | a72f6f4e (2025-02-19), METADATA libcap-2.69. Android.bp: libcap, getcap, setcap and a host `_makenames` generator, `min_sdk_version: "29"`. No capsh/getpcaps |
| Termux packages/libcap | 2.78; `PTHREADS=no PAM_CAP=no RAISE_SETFCAP=no OBJCOPY=llvm-objcopy`; patches drop tests, build `_makenames` with host gcc, and point capsh's SHELL at the Termux prefix |
| Alpine main/libcap | 2.78; fortify.patch (musl) |
| buildroot | 2.78, no patches, hash from `sha256sums.asc` |
| OpenWrt package/libs/libcap | 2.69, 3 patches |

Chosen approach:
- Plain make, no configure. Variables: `CC BUILD_CC=gcc AR RANLIB OBJCOPY SHARED=no LIBCSTATIC=yes PTHREADS=no
  GOLANG=no PAM_CAP=no USE_GPERF=no COPTS="$CFLAGS -DSHELL=\"/system/bin/sh\""`.
- `make -C libcap libcap.a`, then `make -C progs capsh getpcaps getcap setcap`. `libcap.a` and `sys/capability.h` are copied
  into the prefix, where arp-scan, bind, bpftool, cifs-utils and mtr use them (util-linux does not).
- No patches. CHECKSUM_SOURCE: kernel.org `sha256sums.asc`, autosigner key
  `B8868C80BA62A1FFFAF5FDA9632D3A06589DA6B1`.

Why:
- Termux's patches are workarounds for its prefix and host compiler. `BUILD_CC=gcc` builds `_makenames` on the
  host, and `-DSHELL` replaces the capsh patch (`/bin/bash` would not exist).
- `PTHREADS=no` avoids libpsx and its `-Wl,-wrap,pthread_create`, as Termux and AOSP do. `GOLANG`, `PAM_CAP` and
  `USE_GPERF` are forced off so auto-detection on the build host cannot change the build.
- `SHARED=no LIBCSTATIC=yes` makes progs/Makefile link `--static`. Without `LIBCSTATIC`, libc stays dynamic.

### libcap-ng 1.0 and util-linux 2.42.4 (setpriv, lsblk, blkid, findmnt, lscpu)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/util-linux | absent (HTTP 404). platform/external/libcap-ng 8dd5e09d (2024-07-31), 0.8.5 |
| Termux packages/util-linux | 2.42.4, 16 patches. Bionic-relevant: versionsort.patch (strverscmp/versionsort in libmount tab_parse.c), sys-utils-irq-common.patch, schedutils-sched_attr.h.patch, lib-sysfs.c.patch (`/dev/block/` names), SysV IPC stubs, nsenter; cache vars include `ac_cv_type_struct_fanotify_event_info_header=no`; links libandroid-glob/libandroid-posix-semaphore. versionsort.patch at commit 433f5e9e9d6de387f7e37ba41ce9e81356861531 |
| Termux packages/libcap-ng | 0.9.6, `--without-python --without-python3` |
| people.redhat.com (libcap-ng) | lists only up to 0.8.5; 1.0 is on github.com/stevegrubb/libcap-ng |
| Alpine main/util-linux | 2.42.4, musl patches |
| buildroot | 2.41.5, 3 patches (mount API, uuid.pc, loopdev) |
| OpenWrt package/utils/util-linux | 2.42.2, no patches |

Chosen approach:
- libcap-ng: GitHub tag archive v1.0, `./autogen.sh`, `configure_std --without-python --without-python3
  --disable-cap-audit`, then `make -C src libcap-ng.la` and install, and since v2.6
  `make -C utils` (`pscap`, `netcap`, `filecap`). CHECKSUM_SOURCE: GitHub tag archive. Upstream
  publishes no checksum or signature for 1.0; the sha256 equals the termux-packages pin and the sha512 equals Arch
  Linux's PKGBUILD 1.0-1.
- util-linux: `ac_cv_type_struct_fanotify_event_info_header=no configure_std --without-python --without-systemd
  --without-udev --without-ncursesw --without-ncurses --without-tinfo --without-readline --without-libmagic
  --without-selinux --without-audit --without-cryptsetup --without-btrfs --without-econf
  --disable-makeinstall-chown --disable-makeinstall-setuid --disable-liblastlog2 --disable-pam-lastlog2
  --with-cap-ng`, then `make setpriv lsblk blkid findmnt lscpu LDFLAGS="$LT_LDFLAGS"`; since v2.6 the
  make targets also name the 15 programs, and patches 0003 and 0004, of "More programs of recipes that already existed".
- blkid is installed as the wrapper `blkid-ng`.
- Patch `util-linux/0001-libmount-versionsort-from-termux.patch`: Termux `versionsort.patch` at 433f5e9e (the
  strverscmp comes from musl, MIT). It is rebased to 2.42.4, and strverscmp is made static so it cannot clash with
  a libc definition. musl's `COPYRIGHT` (MIT, Rich Felker et al.) ships as `LICENSE.musl-COPYRIGHT`, from the
  pinned musl 1.2.5 release tarball (as for cifs-utils).
- CHECKSUM_SOURCE: kernel.org `sha256sums.asc`, autosigner key `B8868C80BA62A1FFFAF5FDA9632D3A06589DA6B1`.

Why:
- The survey recommended `--disable-all-programs` plus explicit `--enable-*`. findmnt has no `--enable` switch and
  would stay disabled, so all programs stay enabled in configure. Only the listed make targets, and the libraries
  they need, are built.
- bionic has no `<sys/fanotify.h>` (no `fanotify_init`/`fanotify_mark` wrappers), so libmount's fanotify monitor is
  disabled through the cache variable, as Termux does it.
- bionic lacks `strverscmp()` and `versionsort()`, which libmount uses with `scandirat()` for fstab.d-style
  directories. Termux's shim is taken.
- Of the survey's list of post-29 functions to force to `no` (`close_range`, `copy_file_range`, `pidfd_*`,
  `qsort_r`, `renameat2`, `sched_setattr`, `statx`), `CONFIG_SITE` marks those after API 35 (`qsort_r`,
  `sched_setattr`); the others are declared at API 35.
- Most other Termux patches touch programs not built here (ipcs/ipcmk/ipcrm, irq tools, lsfd; nsenter, built since
  v2.6 as `nsenter-ng`, has a patch of its own) or its prefix. The optional lib-sysfs.c.patch is not applied, so lsblk may print `/dev/<name>` instead of the
  `/dev/block/` path [I, survey].
- setpriv needs libcap-ng, so libcap-ng 1.0 is built for it.
- setpriv (v2.2): bionic `getpwuid()` returns NULL `pw_passwd`/`pw_gecos` for Android IDs; upstream `passwd_copy()`
  `xstrdup()`s every field and aborts (xalloc.h assertion) on any `--reuid`/`--regid`. Patch 0002 copies NULL
  fields as NULL.

### htop 3.5.3
Sources checked:
| Source | Observed |
|---|---|
| AOSP | no external/htop (404); external/ncurses 34cc2444 (2022-11-04), 6.3 |
| Termux packages/htop | 3.5.3 from the GitHub archive + `./autogen.sh`, `ac_cv_lib_ncursesw6_addnwstr=yes LIBS=-landroid-support`; patches access-procstat-file/proc-stat (fallback for an unreadable `/proc/stat`, app sandbox only) |
| Alpine main/htop, OpenWrt packages admin/htop | 3.5.3, no patches |
| buildroot | 3.5.1, hash from upstream `.sha256`, no patches |
| Zackptg5 | htop 3.2.2 `--enable-static --enable-unicode`, removes `-rdynamic` from Makefile.am, `ffsl` -> `__builtin_ffsl` |

Chosen approach: `ac_cv_header_execinfo_h=no ac_cv_search_backtrace=no LIBS=-lm configure_std --enable-unicode --disable-sensors --disable-delayacct
--disable-capabilities --disable-hwloc --disable-unwind --enable-affinity`, then `make`. Static, with the phase-1
ncursesw. No patches. The two cache answers hide `execinfo.h`: with it, htop links `backtrace_symbols()`, which
in the static libc.a needs `dladdr()` from libdl, and crash-handler backtraces are not needed.
CHECKSUM_SOURCE: `htop-3.5.3.tar.xz.sha256` published in the GitHub release.

Why:
- `LIBS=-lm`: `pow`/`log10` live in `libm.a`. configure's `ceil()` probe is satisfied by a compiler builtin, so
  configure never adds `-lm` by itself.
- libsensors, libsystemd and libnl are dlopen()ed at runtime, which a static binary cannot do, so those features
  are disabled.
- Termux's `/proc/stat` patches only matter in the app sandbox. This module runs as root.
- The survey (at API 29) suggested `ac_cv_func_memfd_create=no`; at API 35 `memfd_create` (API 30) is declared and
  not forced.
- `-rdynamic` (Makefile.am) is left in. The survey judged it harmless with `-static` [I].
- The survey's ncurses with built-in fallbacks was not used. See the phase-1 ncurses section.

### libevent 2.1.13 and tmux 3.8a
Sources checked:
| Source | Observed |
|---|---|
| AOSP | no external/tmux; external/libevent 5b388e72 (2025-03-17), 2.1.12-stable |
| Termux packages/tmux | 3.8, `--with-TERM=screen-256color --enable-sixel --enable-utf8proc`, libandroid-glob; patches: configure.ac (drop the strtonum/reallocarray/recallocarray run tests, so compat is always used), compat-setproctitle.c (include stdlib.h), tmux.h (socket prefix) |
| Termux packages/libevent | 2.1.13 via CMake, OpenSSL/tests/samples off; patches: evdns (net.dns1/2 properties, unused by tmux), evutil_rand, evutil (`__USE_GNU` for pipe2), CMakeLists |
| Alpine main/tmux, main/libevent | 3.8 and 2.1.13, no patches |
| buildroot | tmux 3.6b, libevent 2.1.13 (+LibreSSL patch) |
| OpenWrt packages utils/tmux | 3.8 |

Chosen approach:
- libevent: `configure_std --disable-openssl --disable-mbedtls --disable-samples --disable-libevent-regress
  --disable-debug-mode`, then `install_lib`. CHECKSUM_SOURCE: release `.asc`, key
  `7A02B3521DC75C542BA015456AFEE6D49E92B601`.
- tmux: `CPPFLAGS += -D_PATH_TMP=\"/data/local/tmp/\" -Dreallocarray=tmux_reallocarray`, then `configure_std
  --disable-utf8proc --enable-static` and `make`. Static, with ncursesw and libevent. No patches.
- When `TMUX_TMPDIR` is unset, the wrapper sets it to the caller's `TMPDIR` for other uids (`/data/local/tmp` when
  that is unset; apps such as Termux cannot write `/data/local/tmp` and have their own `TMPDIR`) and to the root-only
  `/data/local/android-linux-tools/tmp` for root (it stops with a message if that directory cannot be used; see
  "Temporary files and root"), and `SHELL=/system/bin/sh` when that is unset (`ndk/scripts/stage.py`).
- tmux CHECKSUM_SOURCE: upstream publishes no checksum or signature. The sha256 equals the GitHub release asset
  digest.

Why:
- bionic's `<paths.h>` has no `_PATH_TMP`, so tmux's compat.h would fall back to `/tmp/`, which does not exist on
  Android. compat.h uses `#ifndef`, so a CPPFLAGS define is enough and no patch is needed.
- The "working reallocarray" probe is a run test, so a cross build always adds `compat/reallocarray.c`. That copy
  clashed with bionic's `reallocarray` in `libc.a` during the static link, so it gets its own name. The survey
  expected no conflict here.
- The always-compat outcome matches what Termux's configure.ac patch forces, so that patch is not needed.
- `--disable-utf8proc` avoids a dependency, since Linux uses `wcwidth`. The survey's `--with-TERM=screen-256color`
  is not passed.
- libevent uses the autotools tarball rather than Termux's CMake build. epoll, eventfd, pipe2 and arc4random are
  all in bionic.

### nano 9.4
Sources checked:
| Source | Observed |
|---|---|
| AOSP | absent (404) |
| Termux packages/nano | 9.3; `ac_cv_header_glob_h=no ac_cv_header_pwd_h=no gl_cv_func_strcasecmp_works=yes --enable-utf8 --with-wordbounds`, deps libandroid-support, ncurses, libmagic; src-files.c.patch (`/bin/sh` and `/tmp/` -> Termux prefix) |
| Alpine main/nano, OpenWrt packages utils/nano | 9.3, no patches |
| buildroot | 9.2 + a uclibc-only getrandom patch |
| Zackptg5 | nano 7.2 via NDK |

Chosen approach: `configure_std --enable-utf8 --disable-libmagic --disable-speller --with-wordbounds`, then
`make`. Static, with ncursesw. No patches. CHECKSUM_SOURCE: `.asc`, Benno Schulenberg key
`168E6F4297BFD7A79AFD4496514BBE2EB8E1961F`.

Why:
- Termux's `glob_h`/`pwd_h=no` are for its API-24 baseline (glob is API 28, getpwent API 26), so they are not
  needed at 29.
- The optional path patch was not taken. nano uses `$TMPDIR` before `P_tmpdir` (`"/tmp/"` in NDK stdio.h), and
  its wrapper exports `TMPDIR=/data/local/tmp` when it is unset.
- When `$SHELL` is unset, nano's fallback shell is still `/bin/sh` [survey, from the Termux patch].

### less 710
Sources checked:
| Source | Observed |
|---|---|
| AOSP | absent (404); toybox has no less |
| Termux packages/less | 710, deps ncurses and pcre2, `--with-regex=pcre2 --with-editor=editor`, `autoreconf -fi`, no patches |
| Alpine, buildroot, OpenWrt packages utils/less | 710, no patches |

Chosen approach: `LIBS=-lncursesw configure_std --with-regex=posix`, then `make`. Static. Patches
`0001-nested-escape-in-osc.patch` and `0002-osc-type-overflow.patch`: upstream's fixes of two ways past the `-R`
filter for escape sequences (CVE-2026-145754, CVE-2026-158802), from versions 713 and 715; 710 is the newest one
released for general use. Drop them with the next release.
CHECKSUM_SOURCE: GNU `.sig`, Mark Nudelman key `AE27252BD6846E7D6EAE1DD6F153A7C833235259`. buildroot and OpenWrt
pin the same sha256.

Why:
- No surveyed distro patches less.
- POSIX regex uses bionic's `regcomp`/`regexec`, so there is no pcre2 dependency.
- `LIBS=-lncursesw` provides `tgetent`, as the survey recommended. Terminal descriptions come from the module's
  terminfo (`TERMINFO` is set by the wrapper).
- The survey's runtime notes are not handled in the build: a read-only `$HOME` can be avoided with
  `LESSHISTFILE=-`, and the editor comes from `$EDITOR`.

### oniguruma 6.9.10 and jq 1.8.2
Sources checked:
| Source | Observed |
|---|---|
| AOSP | no external/jq or external/oniguruma (404) |
| Termux packages/jq, packages/oniguruma | 1.8.2 and 6.9.10, `--with-oniguruma`, no patches |
| Alpine, buildroot, OpenWrt packages | jq 1.8.2 and oniguruma 6.9.10, no patches; buildroot onig hash from the upstream `.sha256` |
| Zackptg5 | jq-1.7 via NDK |

Chosen approach:
- oniguruma: `configure_std`, then `install_lib`. CHECKSUM_SOURCE: `onig-6.9.10.tar.gz.sha256` published in the
  GitHub release.
- jq: `configure_std --with-oniguruma=$DEPROOT --disable-docs --disable-maintainer-mode --disable-valgrind`.
  `src/config_opts.inc` is then regenerated from `./config.status --config`, with the builder paths rewritten
  (prefix -> `/usr`, sysroot -> `/ndk-sysroot`). Finally `make LDFLAGS="$LT_LDFLAGS"` (`-all-static`).
- No patches. CHECKSUM_SOURCE: `sha256sum.txt` in the GitHub release jq-1.8.2.

Why:
- `--with-oniguruma=builtin` expects `modules/oniguruma`, which is not in the jq-1.8.2 tarball (verified), so
  oniguruma is built separately. This is the survey's option B.
- `jq --build-configuration` embeds the configure command line, which would otherwise carry builder paths.
- No distro patches either package. The functions jq probes (`strptime`, `timegm`, `gmtime_r`, `__thread`, ...)
  are all in bionic. `strptime/1` edge cases may differ from glibc [survey].

### sqlite 3.55.0 (sqlite3)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/sqlite | 38878b88 (2025-03-26, "Enable SQLITE_ENABLE_DBSTAT_VTAB"), METADATA 3.42.0; source of Android's own sqlite3 CLI |
| Termux packages/libsqlite | FTS3/4/5, readline, rtree, session, many `-DSQLITE_ENABLE_*`; src-os_unix.c.patch removes the `__ANDROID__` 2 GiB ftruncate guard and moves temp dirs to the prefix |
| Alpine, buildroot, OpenWrt packages libs/sqlite3 | 3.54.1, no patches |

Chosen approach:
- The amalgamation and CLI shell are compiled directly, with no configure: `$CC $CPPFLAGS $CFLAGS
  -DSQLITE_THREADSAFE=1 -DSQLITE_OMIT_LOAD_EXTENSION -DSQLITE_ENABLE_FTS5 -DSQLITE_ENABLE_RTREE
  -DSQLITE_ENABLE_DBSTAT_VTAB -DSQLITE_ENABLE_MATH_FUNCTIONS -DHAVE_USLEEP -DHAVE_EDITLINE=1 shell.c sqlite3.c
  $LDFLAGS -ledit -lncurses -lm`; `DEPS="libedit"`. sqldiff and sqlite3_rsync are built without libedit.
- Static. Patch `0001-fts5-aux-cursor-at-eof.patch`: upstream check-in `c4b3ee0d69` (after 3.55.0) applied to the
  amalgamation; an FTS5 auxiliary function called on an "ORDER BY rank" cursor already at EOF reported freed
  position-list data (CVE-2026-152923), now "no such cursor". Patches `0002` to
  `0013`: upstream's later fixes of the other CVEs of 3.55.0 that reach these programs (FTS5: CVE-2026-154739 to
  -154742, -161338, -161339, -162306; R-Tree: -162305; core: -162312, -162442, -162672), one patch per upstream
  commit, each with its source; `0012` is a change in the core that `0002` and `0007` rely on, `0013`
  puts the check of `0001` back after `0002`. The FTS3/4 one (CVE-2026-162307) is left out: FTS3 and FTS4 are not
  compiled in. Drop each with the first release that contains the fix.
- CHECKSUM_SOURCE: the SHA3-256 `21ba7950...` published on sqlite.org/download.html, verified at pin time.

Why:
- This is the survey's "simplest" option. It avoids the autosetup build and the differences between its option
  spellings and the legacy autoconf ones.
- Extension loading needs dlopen, which a static binary cannot do.
- Line editing (since v2.9-r12): shell.c supports readline, editline and linenoise. readline is GPL-3.0 and would
  make sqlite3 GPL; linenoise publishes no versioned releases. libedit (the libedit recipe below) is BSD-licensed,
  and `HAVE_EDITLINE` also gives the shell its readline-style completion of keywords, tables and columns.
  `--cmdline-edit off` turns editing off. History: `$SQLITE_HISTORY`, else an existing
  `$XDG_STATE_HOME/sqlite_history`, else `.sqlite_history` in the home directory, which shell.c takes from
  `getpwuid()` before `$HOME`; bionic's entries for Android ids name `/`, so history is kept across sessions only
  when `SQLITE_HISTORY` names a writable file.
- DBSTAT is enabled as in AOSP. The survey also suggested `--enable-session`, which is not enabled.
- Termux's ftruncate patch is not applied. The `__ANDROID__` guard in `robust_ftruncate()` stays, and per the
  survey it ignores truncation beyond 2 GiB (it matters for VACUUM/truncate of databases > 2 GiB).
- Temp files use `$TMPDIR`, which the wrapper sets to `/data/local/tmp` when it is unset.

### libedit 20260512-3.1 (library for sqlite3)
Sources checked:
| Source | Observed |
|---|---|
| Upstream | thrysoee.dk/editline: autotools port of NetBSD's libedit; no signature or checksum; scripted downloads get a browser check (HTTP 454) |
| Termux packages/libedit | 20260512-3.1 from the upstream tarball (sha256 `432d5e7e...`), depends on ncurses; `CFLAGS+=" -D__STDC_ISO_10646__=201103L -DNBBY=CHAR_BIT"`; src-readline.c.patch (`history_truncate_file` temp file under its prefix instead of `/tmp`, `username_completion_function` returns NULL on Android), src-vi.c.patch (vi-mode `v` temp file under its prefix) |
| Debian libedit 3.1-20260512-1 | orig.tar.gz with the same sha256 (Ubuntu's listing) |
| buildroot package/libedit | selects ncurses; needs wchar |

Chosen approach: `configure_std --disable-examples` with Termux's two defines and `-DHAVE_WCSDUP=1` added to `CFLAGS`, `make -C src`,
`install_lib -C src install` (`libedit.a`, `histedit.h`, `editline/readline.h`). `DEPS="ncurses"`. Static. No
patches. URL: `https://snapshot.debian.org/file/b2ccdbec187a5ad4338ff6f75f8a190fdabe2c5f`, the Debian orig.tar.gz
by its content address (as the Dockerfile fetches bc), saved as `libedit-20260512-3.1.tar.gz`. CHECKSUM_SOURCE:
none upstream; the sha256 equals Termux's pin of the upstream tarball.

Why:
- bionic defines neither `__STDC_ISO_10646__` (chartype.h stops without it) nor `NBBY`; Termux adds both.
- `HAVE_WCSDUP`: wcsdup.c tests it before it includes config.h, so configure's result never reaches it and it
  defines `wcsdup` next to bionic's; the static sqlite3 link then fails with a duplicate symbol (seen in the first
  v2.9-r12 run).
- Termux's patches are not applied. They change run-time paths, not the build: sqlite3 calls neither
  `history_truncate_file` nor user-name completion (its completion function sets `rl_attempted_completion_over`),
  and vi mode's `v` (edit the line in `$EDITOR`) fails to make its `/tmp` file on Android instead of running.
- bionic (API 35) has no `vis`, `unvis` or `reallocarr`, so libedit's own vis.c, unvis.c and reallocarr.c are
  compiled; it has `strlcpy`, `strlcat`, `getline` and `wcsdup`, so strlcpy.c, strlcat.c (ISC) and getline.c are not
  built and wcsdup.c compiles to nothing (with `-DHAVE_WCSDUP=1`, above).
- Licence: COPYING is the BSD-3-Clause text of the University of California. The compiled files with other holders
  (The NetBSD Foundation: chartype.c, eln.c, filecomplete.c, literal.c, readline.c, read.h, vis.c; Joerg
  Sonnenberger: reallocarr.c; all BSD-2-Clause) go to `LICENSE.source-notices`.
- `tgetent` comes from ncurses, so the shell reads the module's terminfo; with an unknown `TERM` libedit falls back
  to dumb terminal settings, with a warning.

### zstd 1.6.0
Pinned at 1.6.0 (2026-11-23; CVE-2026-124851: streaming decompression of crafted data could expose an internal
buffer of up to 64 KiB, affecting 1.5.1 through 1.5.7); the make variables, install targets, the `__ANDROID__`
qsort_r guards and the notice-file headers the recipe relies on are unchanged from 1.5.7, at which the sources below
were surveyed. The dependants (perf, erofs-utils, squashfs-tools, android-tools, trace-cmd, and since v2.9-r12
rsync) use no API that 1.6.0 removed (`ZSTD_copyCCtx`, `ZSTD_copyDCtx`). rizin keeps its own bundled 1.5.7 (one-shot
`ZSTD_decompress` only).
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/zstd | 415469b3 (2025-03-05), v1.5.7; Android.bp builds libzstd only (`-DZSTD_HAVE_WEAK_SYMBOLS=0 -DZSTD_TRACE=0`), no CLI |
| Termux packages/zstd | 1.5.7 via build/cmake with programs, LZMA and zlib on, LZ4 off; patch only removes contrib gen_html |
| Alpine, buildroot, OpenWrt packages | 1.5.7, no patches; buildroot hash from upstream `.sha256` |
| Zackptg5 | v1.5.5 |

Chosen approach: `make -C programs zstd CC AR MOREFLAGS="$CFLAGS" LDFLAGS HAVE_ZLIB=0 HAVE_LZMA=0 HAVE_LZ4=0
HAVE_THREAD=1 ZSTD_LEGACY_SUPPORT=0 BACKTRACE=0`. Static. The wrappers `unzstd` (`-d`) and `zstdcat` (`-dcf`)
call the same binary. No patches. CHECKSUM_SOURCE: `.sha256` and `.sig`, key
`4EF4AC63455FC9F4545D9B7DEF8FE99528B52FFD`.

Why:
- Upstream already handles bionic. `zstd_deps.h` and `cover.c` skip `qsort_r` under `__ANDROID__`, so
  `-D_GNU_SOURCE` is not added (it would select the API-36 `qsort_r`).
- `BACKTRACE=0`: `backtrace()` is API 33.
- The survey suggested `HAVE_ZLIB=1` (NDK `libz.a`). The recipe builds without gzip, lzma or lz4 formats, which
  the separate xz and lz4 tools cover.
- Since v2.5 the recipe also builds `lib/libzstd.a` with the same flags and installs it, the headers and
  `libzstd.pc` into the build prefix (`install-static install-includes install-pc`), used by android-tools,
  erofs-utils, perf, rsync (since v2.9-r12), squashfs-tools and trace-cmd; the program is unchanged.

### xz 5.8.5 (xz, unxz, xzcat)
Sources checked:
| Source | Observed |
|---|---|
| AOSP | no external/xz (404); external/xz-embedded d2c16535 (2024-05-30, decoder only) and external/lzma 2311e53f (2024-12-04, LZMA SDK 24.09) are not XZ Utils |
| Termux packages/liblzma | 5.8.4, `--enable-sandbox=no`; configure.patch only changes libtool's Android shared-library versioning |
| Alpine, buildroot, OpenWrt packages utils/xz | 5.8.4, no patches |

Chosen approach: `configure_std --enable-sandbox=no --disable-doc --disable-scripts --disable-lzmainfo
--disable-lzmadec --disable-xzdec --disable-lzma-links`, then `make LDFLAGS="$LT_LDFLAGS"`. Only `src/xz/xz` is
installed, and `unxz` (`-d`) and `xzcat` (`-dc`) are wrappers. `make -C src/liblzma install` also puts
`liblzma.a` and its headers into the build prefix for bcc, bpftrace, erofs-utils, squashfs-tools and perf (the xz
program is unchanged). No patches. CHECKSUM_SOURCE: `.sig`, Lasse Collin
key `3690C240CE51B4670D30AD1C38EE757D69184620`.

Why:
- No patches are needed.
- The sandbox is disabled as in Termux, for a deterministic build. Landlock needs Linux 5.13+, so on most Android
  kernels the sandbox would be a no-op anyway.
- `--disable-scripts`: xzdiff/xzgrep need `/bin/sh` paths.

### lz4 1.11.1 (lz4, unlz4, lz4cat)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/lz4 | f2a71744 (2024-10-02), v1.10.0 |
| Termux packages/liblz4 | 1.11.0 via build/cmake, no patches |
| Alpine, buildroot | 1.10.0, no patches |
| OpenWrt | not found by name |

Chosen approach: `make -C programs lz4 CC AR CFLAGS LDFLAGS`. Static. `unlz4` (`-d`) and `lz4cat` (`-dc`) are
wrappers. No patches. CHECKSUM_SOURCE: `.sha256` published in the GitHub release.

Why:
- lz4 is plain C99 and POSIX, and threads come from bionic's pthread. No one patches it.
- 1.11.0 was 4 days old at survey time, and only Termux had shipped it. The survey therefore rated it less proven
  than 1.10.0.
- Since v2.5 the recipe also builds `lib/liblz4.a` and installs it with its headers and `liblz4.pc`
  (`make -C lib install BUILD_SHARED=no`), used by android-tools, erofs-utils, rsync (since v2.9-r12) and
  squashfs-tools; the program is unchanged.

### rsync 3.5.2 (dynamic)
Sources checked:
| Source | Observed |
|---|---|
| AOSP | absent (404) |
| Termux packages/rsync | 3.5.2 with system popt/zlib, openssl, xxhash, zstd, lz4, iconv, idn2; `--disable-xattr-support`; patches: lib/getpass.c `#ifndef HAVE_GETPASS`, rsync.h lock file path |
| Alpine main/rsync | 3.5.2; dont-use-nobody, syscall-skip-unsupported-symlink-chmod, 2 test patches |
| buildroot | 3.5.2 + openssl pkg-config patch |
| OpenWrt packages net/rsync | 3.5.1 |
| Zackptg5 | 3.2.7 via NDK |

Chosen approach:
- `LINKAGE=dynamic`, `DEPS="zstd lz4"`. `configure_std --disable-openssl --disable-xxhash --enable-zstd
  --enable-lz4 --disable-md2man --disable-iconv --disable-acl-support --enable-xattr-support --with-included-popt
  --with-included-zlib --disable-idn --with-rsh=ssh`, then `make rsync`. No patches.
- CHECKSUM_SOURCE: `.asc`, key `8EDF88F4731A1E8B45D67FBE6909546B2C52EC2D`. buildroot pins the same sha256.

Why:
- rsync:// and daemon mode resolve names with `getaddrinfo`, so the binary is dynamic.
- Since v2.9-r12 rsync links the static libzstd and liblz4 of the zstd and lz4 recipes, so `-z` can negotiate
  `--compress-choice=zstd` or `lz4` (Termux enables both too); configure stops when either library is missing.
  The other optional dependencies stay off: the build needs the bundled popt and zlib besides.
- `lchmod` (API 36, in `libc.a`) is covered by `CONFIG_SITE`.
- bionic has no `getpass`, so `AC_REPLACE_FUNCS` builds lib/getpass.c. Termux's guard patch is not needed.
- bionic has no `<sys/acl.h>`, so ACL support is off. Since v2.9-r12 xattr support (`-X`) is on (Termux turns it
  off): bionic has the `l*xattr` calls, and `--enable-xattr-support` takes configure's Linux branch for the
  `linux-android` host. As rsync(1) says, root copies every namespace except `system.*` (so `security.selinux`
  labels too) and other users only `user.*`.
- The default remote shell is `ssh`, which in the module is dropbear's `dbclient` (README); use `-e`/`--rsh` for
  another one, or daemon mode. The survey's
  `--with-rsyncd-conf=/data/local/etc/rsyncd.conf` is not passed, so a daemon needs `--config`.

### tree 2.3.2
Sources checked:
| Source | Observed |
|---|---|
| AOSP | absent (404) |
| Termux packages/tree | 2.3.2, plain make with `-D_LARGEFILE64_SOURCE -D_FILE_OFFSET_BITS=64`, dep libandroid-support, no patches |
| Alpine 2.3.2, buildroot 2.2.1, OpenWrt packages utils/tree 2.3.1 | no patches |

Chosen approach: `make CC CFLAGS="$CFLAGS -std=c11 -D_LARGEFILE64_SOURCE -D_FILE_OFFSET_BITS=64" LDFLAGS`. Static.
No patches. CHECKSUM_SOURCE: upstream publishes no checksum or signature, so the sha256 was pinned at download.

Why:
- Upstream supports the NDK directly. The Makefile has an "Android NDK" block with the same defines and requires
  API >= 26.
- tree.h declares its own `strverscmp` for `__ANDROID__`, and `strverscmp.o` is always linked.
- Overriding CFLAGS drops the default `-Wconversion`/`-Wpedantic`.

### pv 1.12.7
Sources checked:
| Source | Observed |
|---|---|
| AOSP | absent |
| Termux packages/pv | 1.12.7, `--disable-ipc`; copy_file_range.patch (raw `syscall(__NR_copy_file_range)` for Android < API 34) |
| Alpine 1.12.7, buildroot 1.10.5, OpenWrt packages utils/pv 1.12.0 | no patches |

Chosen approach: `configure_std --disable-ipc --disable-copy-file-range`, then `make`. Static. Patch 0001
(written for this module): the shared cursor lock file `$TMPDIR/pv-<tty>-<euid>.lock` (`src/pv/cursor.c:101-125`)
is used only if it is a regular file of the effective uid with at most one link; otherwise `-c` turns cursor
positioning off. It is shared by every pv of that euid on that tty, so `O_EXCL` is not possible; in
`/data/local/tmp` the shell user could otherwise create it first for root's pv and hold the lock.
CHECKSUM_SOURCE: a detached signature `.txt` exists, but its key could not be obtained at pin time, so the
sha256 was pinned at download.

Why:
- `copy_file_range` (API 34) is in `libc.a`; it was hidden by the API-29 headers of the first v2 build and is visible at API 35. A probe that says yes would mean an
  implicit declaration in src/pv/transfer.c. Termux's syscall patch is not taken.
- `--remote` and `-d` use SysV shm/msg, which Android does not offer, so IPC is off as in Termux.

### bash 5.3.20
Sources checked:
| Source | Observed |
|---|---|
| AOSP | no external/bash; Android uses mksh (external/mksh 15480768, 2024-12-06) |
| Termux packages/bash | 5.3.20; `--enable-multibyte --without-bash-malloc --with-installed-readline --enable-progcomp` + `bash_cv_job_control_missing=present bash_cv_sys_siglist=yes bash_cv_func_sigsetjmp=present bash_cv_unusable_rtsigs=no ac_cv_func_mbsnrtowcs=no bash_cv_dev_fd=whacky bash_cv_getcwd_malloc=yes`; 13 patches, mostly prefix paths; functional: readline complete.c (no getpwent), loadables fdflags/getconf |
| Alpine main/bash | 5.3.9 (bash-noinfo.patch) |
| buildroot | 5.2.37 (+2) |
| OpenWrt packages utils/bash | 5.3 with 22 patches = upstream patches |
| Zackptg5 | bash 5.2 with Termux-derived patches |

Chosen approach:
- bash-5.3 plus the official `bash53-001`..`bash53-020` (patchlevel 20). They are fetched as `EXTRA_SRCS`, each
  pinned by sha256 and verified against its `.sig` at pin time, and applied with `patch -p0`.
- `configure_std --enable-static-link --without-bash-malloc --enable-multibyte --without-installed-readline
  --with-curses` plus Termux's cache answers above, plus `bash_cv_func_strchrnul_works=yes
  ac_cv_func_working_mktime=yes`.
- `CPPFLAGS += -DDEFAULT_PATH_VALUE="/system/bin:/system/xbin:/vendor/bin:/product/bin:/data/local/bin"
  -DSTANDARD_UTILS_PATH="/system/bin:/system/xbin"`.
- Static, with the bundled readline on ncursesw.
- Patch `0001-temporary-files-in-ALT_BASH_TMPDIR.patch`: `fc` runs the file it wrote to `$TMPDIR` by name after the
  editor, and in `/data/local/tmp` the shell user could replace root's. The wrapper names the root-only
  `/data/local/android-linux-tools/tmp` for root; if that cannot be used, bash takes `$TMPDIR`.
- `ac_cv_func_faccessat=no`: bionic's `faccessat()` refuses every flag with `EINVAL`, and bash asks with `AT_EACCESS`
  (`lib/sh/eaccess.c`). Until v2.9-r14 `[ -r ]`, `[ -w ]` and `[ -x ]` were therefore false for every file, and
  temporary files went to the current directory because no other one counted as writable.
- CHECKSUM_SOURCE: GNU `.sig` for the tarball and every patch, Chet Ramey key
  `7C0135FB088AAF6C66C650B9BB5869F064EA74AB`.

Why:
- configure runs AC_RUN tests, and a cross build needs answers for them. The bionic answers are Termux's.
- `strchrnul` and `mktime` also need answers. Otherwise configure builds compat copies that clash with `libc.a`
  in a static link.
- config-top.h uses `#ifndef` for the two path macros, so CPPFLAGS sets Android paths without a patch.
- Termux's prefix patches are not needed. Its readline getpwent patch is optional (getpwent only returns Android
  AIDs), and its loadables patches cover code that is not built.
- Temp files use `$TMPDIR`, which the wrapper sets to `/data/local/tmp` when it is unset.

### nmap 7.993 (nmap, nping, ncat; dynamic)
Sources checked (nmap, nping and NSE surveyed on 2026-11-09):
| Source | Observed |
|---|---|
| AOSP | no external/nmap; external/libpcap dd978ad5 (2025-01-13, 1.10.5) and external/lua 9f07dad8 exist |
| Termux packages/nmap | 7.993, `--enable-static --with-liblua=$PREFIX --without-nmap-update --without-zenmap --without-ndiff`; system lua54, libssh2, openssl, pcre2, zlib; nping built. Patches: libdnet-stripped-src-route-linux.c (in6_addr cast), nping-EchoServer.cc (`::bind`), libnetutil-massdns.cc (resolv.conf/hosts under the prefix), protocols.cc/services.cc (`/etc` fallbacks), the four ncat patches. Read at commit 7687cc4fbd5dd833e3709e86c2cd8b9159c9e005 (master 57bf2145ca743a9a639ccc59cecbac9a5756ca25) |
| LineageOS | no android_external_nmap |
| buildroot | 7.992, `--without-liblua` (no NSE), `--with-libdnet=included`; patches libdnet static library, traceroute.cc cstddef (master cdd3776b4ea728fdda5fcde708e25d0a092e6864) |
| OpenWrt packages net/nmap | 7.993-r2, PKG_HASH equals the published SHA256; variant `full` `--with-liblua --with-libssh2 --with-openssl --without-nping`; patches 030-ncat-drop-ca-bundle, 100-nsock OPENSSL_NO_DTLS (1cc5d4c5b8b6e57fde9dac55ab9e3367407b0160) |
| Alpine main/nmap | 7.992, system lua5.4, libssh2, openssl, pcre2, zlib; fortify-source.patch (2ad69f6f61044ac2965b52de45ef7cbdb1502f75) |
| Nix | 7.991, `--with-liblua=lua5_4`, NSE fetchpatches (10c2208b99518c6ec3f51fab79d7e1ab6e03b8b0) |
| Zackptg5 | nmap 7.93 |

Chosen approach:
- `LINKAGE=dynamic`, `DEPS="libpcap openssl"`. ncat is built from a copy of the patched tree:
  `configure_std --with-libpcap=$DEPROOT --with-openssl=$DEPROOT --without-liblua --without-libssh2 --without-libz
  --without-zenmap --without-ndiff --without-nping --without-nmap-update --with-libpcre=included`, `make build-ncat`.
- nmap and nping: `configure_std --datadir=/system/etc/android-linux-tools/share --with-libpcap=$DEPROOT
  --with-openssl=$DEPROOT --with-liblua=included --with-libz --without-libssh2 --with-libpcre=included
  --with-libdnet=included --with-liblinear=included --without-zenmap --without-ndiff --without-nmap-update
  --without-ncat`, `LDFLAGS=... -static-libstdc++`, `make`. `make install-nmap install-nse` into a scratch
  DESTDIR; `share/nmap` (nmap-services, nmap-os-db, nmap-service-probes, nmap-protocols, nmap-rpc,
  nmap-mac-prefixes, nse_main.lua, scripts/, nselib/) is staged as `$ALTDIR/share/nmap`.
- Patch `nmap/0001-ncat-android-paths-from-termux.patch`: Termux's four ncat patches at 7687cc4f, with
  `@TERMUX_PREFIX@/bin/sh` -> `/system/bin/sh` and `@TERMUX_PREFIX@/tmp` -> `/data/local/tmp`.
- Patches 0002 (libdnet route-linux.c in6_addr cast) and 0003 (nping EchoServer.cc `::bind`): Termux's at 7687cc4f.
- Patch `nmap/0004-mass-dns-alt-dns-servers.patch` (written for this module): when `/etc/resolv.conf` cannot be
  opened, mass_dns uses the servers in `ALT_DNS_SERVERS`; the nmap wrapper exports it (tools.tsv flag `dnsenv`),
  as for dig/host.
- Patch `nmap/0005-ncat-unix-dgram-autobind-source.patch` (written for this module): for `ncat -U --udp` without
  `--source`, the source socket is autobound to a unique abstract name (Linux, unix(7)) instead of a name made
  with mkstemp in `$TMPDIR` (`ncat/ncat_connect.c:1046-1063`), which another user of a shared `TMPDIR` such as
  `/data/local/tmp` could take before the bind or replace afterwards.
- CHECKSUM_SOURCE: `sigs/nmap-7.993.tar.bz2.asc`, Nmap Project key `436D66AB9A798425FDA0E3F801AF9F036B9355D0`,
  and the SHA256 in `sigs/nmap-7.993.tar.bz2.digest.txt`.

Why:
- The binaries are dynamic because of `getaddrinfo`. nmap is C++; the NDK libc++ is linked statically, so the only
  DT_NEEDED entries are libc, libm, libdl and libz.
- `NMAPDATADIR` is `<datadir>/nmap`; with `--datadir` under `$ALTDIR` nmap finds its data files without `--datadir`
  or `NMAPDIR`. The bundled Lua 5.4 avoids a separate Lua recipe (other packagers use their system Lua).
- libssh2 is left out (only the ssh-* brute/auth NSE scripts need it).
- Android has no `/bin/sh` and no `/tmp` (ncat), libdnet and nping do not compile against bionic/libc++ unpatched,
  and there is no resolv.conf for mass_dns. Termux points mass_dns at its own resolv.conf instead.
- ncat links the static OpenSSL too (since v2.9-r12; before, it kept its v2.3 configuration without OpenSSL):
  `--ssl`, `--ssl-verify`, `--ssl-cert`/`--ssl-key` and HTTP Digest proxy authentication. `--with-openssl=DIR`
  skips ncat's header and library probes (`ncat/configure.ac:66`), so a missing OpenSSL fails the link instead
  of building without it. `ssl_load_default_ca_certs()` loads OpenSSL's default verify paths (the module's
  `$ALTDIR/etc/ssl/cert.pem`) and then tries ncat's own `ca-bundle.crt` under `NCAT_DATADIR`; that bundle is
  not shipped (as OpenWrt's 030-ncat-drop-ca-bundle), and its caller ignores the failed second load
  (`ncat/ncat_connect.c:166`). Lua (`--lua-exec`) stays off.

### iftop 1.0pre4 (dynamic)
Sources checked:
| Source | Observed |
|---|---|
| AOSP | no external/iftop; external/libpcap dd978ad5 (2025-01-13), 1.10.5 |
| Termux, TUR | absent |
| Alpine main/iftop | 1.0_pre4; gcc15 cfgfile.h prototype fix, MAC address patch |
| buildroot package/iftop | 1.0pre4; 0001 ui_common.h `-fno-common` (extern globals), 0002 rename `pcap_filter` ("multiple definition" in static builds), 0003 function args (gcc 15, from Fedora). Read at commit fcf8bdc62aa419991273ff120d408273c8f85f1e |
| OpenWrt packages net/iftop | 010-gcc10.patch |
| Zackptg5 | 1.0pre4 at API >= 28; forces the configure pthread test and injects Bpthread.h (pthread_cancel emulation with SIGUSR1); `--with-resolver=netdb` |

Chosen approach:
- `LINKAGE=dynamic`. `LIBS=-lncursesw configure_std --with-libpcap=$DEPROOT --with-resolver=netdb`, then `make`.
  libpcap and ncursesw are static.
- Patches 0001-0003: buildroot's at fcf8bdc6, unchanged.
- Patch `iftop/0004-no-pthread_cancel-on-bionic.patch` is written for this module. On `__ANDROID__`, configure's
  POSIX threads probe detaches the worker instead of cancelling it, and iftop.c skips the final cancel of the
  packet capture thread, `packet_loop` (process exit does that anyway).
- CHECKSUM_SOURCE: upstream publishes no checksum or signature. The sha256 was pinned at download and is the same
  file as Alpine community/iftop.

Why:
- The resolver thread calls `getnameinfo`, so the binary is dynamic.
- clang defaults to `-fno-common` (0001). The static libpcap.a link clashes on `pcap_filter` (0002). Prototype-less
  declarations break under C23 defaults (0003).
- bionic has no `pthread_cancel()`/`pthread_testcancel()`, so configure aborted with "can't figure out how to
  compile with POSIX threads". Zackptg5's signal-based emulation was not taken, which keeps the change to two
  `#ifdef`s.
- iftop upstream has been unmaintained since 2014.

### traceroute 2.1.6 (traceroute-ng, dynamic)
Sources checked:
| Source | Observed |
|---|---|
| AOSP | absent (the AOSP iputils fork has traceroute6 only, s20121221) |
| Termux packages/traceroute | 2.1.6, `make prefix=$PREFIX -e`; traceroute-flowlabel.h.patch. Read at commit 53da8982ee353176c6d56a6a19f49a159305e02c |
| Alpine community/traceroute | 2.1.6, reproducible-build.patch |
| buildroot | 2.1.6, no patches |
| OpenWrt | not found under that name |

Chosen approach:
- `LINKAGE=dynamic`. No configure: `make -j1 CC="$CC" DEPEND="$CC -MM -MG" AR RANLIB CFLAGS="$CFLAGS -include
  string.h" LDFLAGS`. Installed as the wrapper `traceroute-ng`.
- Patch `traceroute/0001-flowlabel-h-from-termux.patch`: Termux's at 53da8982, unchanged.
- CHECKSUM_SOURCE: upstream publishes no checksum or signature. The sha256 was pinned at download and equals
  buildroot's traceroute.hash.

Why:
- The binary is dynamic because of `getaddrinfo`/`getnameinfo`.
- bionic's `<netinet/in.h>` pulls in `<linux/in6.h>`, which already defines `struct in6_flowlabel_req`.
- Make.rules derives `gcc` from `CROSS`, so CC, DEPEND, AR and RANLIB are given explicitly.
- traceroute/mod-tcp.c relies on `<string.h>` arriving indirectly. glibc and musl headers provide it that way,
  bionic's do not, hence `-include string.h`. The survey had found no such issue.

### iputils 20250605 (arping-ng, tracepath-ng, dynamic)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/iputils | 9bc2137b (2024-12-20), SNAPSHOT s20121221, an ancient fork |
| Termux packages/tracepath | 20250605; compiles `iputils_common.c tracepath.c` by hand with `-DHAVE_ERROR_H`; tracepath.c patch (time.h, IPUTILS_VERSION). No ping (Android ships /system/bin/ping) |
| Alpine main/iputils | 20250605, getopt_long patch for ping |
| buildroot | 20250605, hash from `sha256sums.asc`, no patches |
| OpenWrt packages net/iputils | 20250605, version-without-git patch |

Chosen approach:
- `LINKAGE=dynamic`. A meson cross file (`system = 'android'`, `cpu_family = 'aarch64'`, c_args/c_link_args from
  CFLAGS/LDFLAGS), then `meson setup b --cross-file cross.ini -DUSE_CAP=false -DUSE_IDN=false -DUSE_GETTEXT=false
  -DBUILD_MANS=false -DBUILD_HTML_MANS=false -DSKIP_TESTS=true -DNO_SETCAP_OR_SUID=true -DBUILD_PING=false
  -DBUILD_CLOCKDIFF=false` and `ninja`.
- Only arping and tracepath are installed, as `arping-ng` and `tracepath-ng`.
- Patch `iputils/0001-meson-optional-libresolv.patch` is written for this module. It changes
  `cc.find_library('resolv')` to optional.
- CHECKSUM_SOURCE: `sha256sums.asc` in the GitHub release, key `2016FEA4858B1C36B32E833AC0DEC2EE72F33A5F`.

Why:
- arping and tracepath resolve host names, so they are dynamic.
- The NDK has no libresolv (the resolver is in libc), so the required `find_library` failed `meson setup`. The patch
  has the same effect as the survey's alternative, an empty libresolv.a, without adding a fake library.
- error.h, getrandom and `__fpending` are in bionic. meson.build has no `host_machine.system()` gate, so
  `system = 'android'` is safe.
- ping is not built, since Android ships its own. clockdiff is not built either.

### sysstat 12.8.1 (iostat, pidstat, mpstat)
Sources checked:
| Source | Observed |
|---|---|
| AOSP | absent |
| Termux, TUR | absent |
| Alpine community/sysstat | 12.7.8, no patches |
| buildroot | 12.7.5, no patches |
| OpenWrt packages utils/sysstat | 12.7.5, `--disable-documentation --disable-sensors`, 010-ldflags.patch |

Chosen approach:
- `configure_std --disable-sensors --disable-pcp --disable-documentation --disable-stripping --disable-file-attr
  sa_lib_dir=/system/etc/android-linux-tools/libexec sa_dir=/data/local/var/log/sa conf_dir=/data/local/etc/sysconfig`,
  then `make iostat pidstat mpstat sar sadc` (sar and sadc since v2.6). Static. No patches.
- The source is the `.tar.xz`. CHECKSUM_SOURCE: the SHA1 `a8edd9b13faac4c03cc30186b50ef379eab553cd`
  published on sysstat.github.io/versions.html. It matches the `.tar.xz` (for 12.8.1 no published checksum covers
  the `.tar.gz`), and was verified at pin time.

Why:
- A grep for bionic-missing functions found none.
- The compiled-in paths are configure variables, so they point to `/data/local/...` and to the module's `libexec`
  (`sa_lib_dir`, where sar finds `sadc`) without a patch.
- iostat, mpstat and pidstat need no daemon. sar and sadc need collected data and were not built before v2.6 (see
  "More programs of recipes that already existed").
- The `.tar.xz` is the file the only published checksum verifies.

### e2fsprogs 1.47.4 (e2fsck-ng, mke2fs-ng, tune2fs-ng, resize2fs-ng)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/e2fsprogs | ef148046 (2025-02-26), METADATA v1.46.6; the upstream tarball itself ships Android.bp. cflags `-Wall -Werror -Wno-*` |
| Termux packages/e2fsprogs | 1.47.4, `--disable-{defrag,e2initrd-helper,fsck,libuuid,libblkid,uuidd} --with-libarchive`; patches qsort, hasmntopt, fsmap.h, clang-compat, paths, libarchive soname (several date from 1.44-1.46) |
| Alpine, buildroot | 1.47.4, no patches; buildroot hash from `sha256sums.asc` |
| OpenWrt package/utils/e2fsprogs | 1.47.4, 3 patches |

Chosen approach:
- `configure_std --disable-fuse2fs --disable-uuidd --disable-fsck --disable-defrag --disable-e2initrd-helper
  --disable-backtrace --without-libarchive --disable-tdb ac_cv_func_qsort_r=no ac_cv_func_backtrace=no`.
- Then `make libs` and only `e2fsck`, `mke2fs`, `tune2fs`, `resize2fs`, `debugfs`, `dumpe2fs`, `e2image` and
  `filefrag`. Static. The wrappers of the first four carry the `-ng` suffix. No patches.
- CHECKSUM_SOURCE: kernel.org `sha256sums.asc`, autosigner key `B8868C80BA62A1FFFAF5FDA9632D3A06589DA6B1`.
- Licences: `NOTICE`, `lib/uuid/COPYING` (the private libuuid), and `LICENSE.source-notices`: the header notices of
  lib/ss and lib/et (MIT S.I.P.B.), lib/support/profile.c (MIT Kerberos) and lib/support/dict.c and dict.h (Kazlib),
  collected at build time; a listed file without a notice stops the build.

Why:
- `qsort_r` (API 36) is in `libc.a` but hidden at API 35: `CONFIG_SITE` says no, and the recipe keeps it explicit.
  `backtrace` (API 33) is declared at API 35 and turned off by `--disable-backtrace` and `ac_cv_func_backtrace=no`. lib/support/sort_r.h then uses its own fallback.
- The internal libuuid/libblkid make the build self-contained. fuse2fs (libfuse), uuidd, the fsck wrapper and
  libarchive are left out.
- hasmntopt/setmntent are API 26, so Termux's hasmntopt patch (for API 24) is not needed.
- `/etc/mke2fs.conf` is absent on Android, so mke2fs uses its built-in defaults or `MKE2FS_CONFIG`.
- Android's own mke2fs/e2fsck are in /system/bin.

### f2fs-tools 1.17.0 (fsck.f2fs-ng, dump.f2fs-ng)
Sources checked:
| Source | Observed |
|---|---|
| git.kernel.org jaegeuk/f2fs-tools | tag `1.17.0` = 83fd39a184df96db5def895ddc55bf68e720ef76 = master head on 2026-11-08; no release tarballs, cgit snapshot only (Alpine uses the same URL) |
| AOSP platform/external/f2fs-tools | d34dcc88 (2025-03-20); Android.bp builds make_f2fs(.static), sload_f2fs, fsck.f2fs, `-DCONF_CASEFOLD -DCONF_PROJID` |
| Termux, TUR | absent |
| Alpine main/f2fs-tools | 1.17.0, musl patch adding `<linux/falloc.h>` to f2fs_io.c |
| buildroot | 1.16.0, musl lseek64/stdbool patches |
| OpenWrt package/utils/f2fs-tools | 1.16.0, `--without-blkid --without-lzo2 --without-lz4`, 1 patch |

Chosen approach:
- The pinned cgit snapshot of tag 1.17.0 (commit 83fd39a184df96db5def895ddc55bf68e720ef76), then `./autogen.sh`
  and `configure_std --without-selinux --without-blkid --without-lzo2 --without-lz4`.
- Then `make -C lib` and `make -C fsck LDFLAGS="$LT_LDFLAGS"` (since v2.6 also `make -C mkfs` and `make -C tools`). Static.
- `fsck.f2fs` is also `dump.f2fs`; it is the same program, and the mode is chosen by argv[0]. Since v2.9-r13 the ZIP
  ships it once and `customize.sh` makes `dump.f2fs` a hardlink of it (`install_link`, "Runtime layout").
- No patches. CHECKSUM_SOURCE: upstream publishes no release tarballs or checksums, so the snapshot's sha256 was
  pinned at download.

Why:
- `preadv2` (API 33) is declared at API 35 and used (`HAVE_PREADV2`); `CONFIG_SITE` marks only functions after
  API 35.
- Alpine's falloc include is unnecessary, because NDK `<fcntl.h>` includes `<linux/falloc.h>`. bionic has
  lseek64, so buildroot's musl patches do not apply.
- blkid, lzo2 and lz4 are off as in OpenWrt. selinux is off because there is no static libselinux.
- mkfs.f2fs was not built before v2.6 (see "More programs of recipes that already existed"); the survey's static
  libuuid for proper UUIDs is not linked.
- Android's own make_f2fs/fsck.f2fs are in /system/bin.

### elfutils 0.197 (libelf for bpftool, bcc, bpftrace, libbpf-tools, ltrace, perf and strace, libdw for perf and strace; eu-stack, eu-readelf, eu-nm, eu-unstrip, eu-addr2line since v2.5)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external/elfutils | 2ddc8edd (2025-03-05), METADATA 0.191; libelf from `libelf/*.c` with `-include AndroidFixup.h` (rawmemchr, canonicalize_file_name) plus argp.h and libintl.h stubs in bionic-fixup/ |
| Termux packages/libelf | 0.197, 12 patches plus copied stdio_ext.h, obstack.h, qsort_r.h, aligned_alloc.c, search/ (full elfutils at API 24) |
| Alpine main/elfutils | 0.195, 4 musl patches |
| buildroot | 0.195 (+`--disable-progs` patch) |
| OpenWrt | 0.196 |

Chosen approach:
- `compat/libintl.h` is a header-only no-op shim (`dgettext`, `gettext`, `textdomain`, `bindtextdomain`), added
  with `-I`.
- configure gets these answers: `ac_cv_search_argp_parse='none required' ac_cv_search__obstack_free='none
  required' ac_cv_search_fts_close='none required'`, plus `configure_std --disable-debuginfod
  --disable-libdebuginfod --without-zstd --without-bzlib --without-lzma --disable-symbol-versioning
  --disable-demangler --disable-textrelcheck`.
- Only `lib/{eu-search,next_prime,crc32,xmalloc}.o` and `libelf/libelf.a` are built. They are archived together
  as `libelf.a`, and libelf.h, gelf.h and nlist.h are installed. No patches.
- CHECKSUM_SOURCE: `.sig`, key `6C2B631563B8D330578D3CB474FD3FA2779E7073`, and `sha512.sum` in the same
  directory.

Why:
- lib/eu-config.h includes `<libintl.h>` unconditionally, and bionic has no gettext.
- configure hard-fails without argp and obstack, which only the eu-* tools use, not libelf. The answers get
  config.h without building them.
- libelf needs those four libeu objects. The rest of libeu needs argp.
- AOSP does the same thing by listing the sources. This avoids Termux's full-elfutils patch set.

v2.5 (the programs; the approach above is replaced, the shipped `libelf.a` keeps the same objects):
- Sources checked (2026-11-09): Termux packages/libelf and packages/argp at termux-packages
  `57bf2145ca743a9a639ccc59cecbac9a5756ca25` (libelf builds the full elfutils with argp-standalone 1.5.0, copied
  obstack.h, `-D__USE_BSD -DFNM_EXTMATCH=0` and patches for `program_invocation_short_name` (lib/color.c,
  lib/system.h), strings.c, strip.c and others).
- `EXTRA_SRCS`: argp-standalone 1.5.0 (GitHub tag archive, sha256
  `c29eae929dfebd575c38174f2c8c315766092cec99a8f987569d0cad3c6d64f6`, the same as Termux) and musl-obstack 1.2.3
  (void-linux, GitHub tag archive, sha256 `9ffb3479b15df0170eba4480e51723c3961dbe0b461ec289744622db03a69395`), each
  built with `configure_std` into a private prefix inside the elfutils build tree, so dependants' sysroots stay as
  before. Their licence notices ship as `LICENSE.argp-standalone` (the LGPL notice of argp-parse.c; the package has
  no licence file) and `LICENSE.musl-obstack`.
- Real configure probes (argp `-largp`, obstack `-lobstack`, bionic's fts), the libintl shim gains `ngettext` and
  `dngettext`, and `compat/progname.h` (`-include`) maps `program_invocation_short_name`/`program_invocation_name`
  to bionic's `getprogname()` instead of Termux's lib/color.c and lib/system.h patches. `-Wno-error`: libcpu's x86
  tables use `%n`, which bionic's format checking rejects.
- elfutils builds its shared libraries unless gprof/gcov is enabled (`BUILD_STATIC`). The recipe builds the static
  archives only (`libelf.a libebl.a libebl_backends.a libcpu.a libdwelf.a libdwfl.a libdwfl_stacktrace.a libdw.a`;
  `libdw.a` contains the others' objects) and links `src/{stack,readelf,nm,unstrip,addr2line}` (since v2.6 also
  `elflint`, `elfcmp`, `size`, `elfclassify` and `strip`) with
  `libdw='../libdw/libdw.a -lz ../libelf/libelf.a' libelf='../libelf/libelf.a -lz'` and empty
  `<prog>_DEPENDENCIES` (the generated Makefile names the .so files). Installed as `eu-<prog>`. No patches.

v2.8 (libdw for perf): the recipe also copies `libdw/libdw.a` and the headers elfutils installs for it (`dwarf.h`,
`elfutils/libdw.h`, `known-dwarf.h`, `libdwfl.h`, `libdwelf.h`, `version.h`) into `libdw/` of its package, a
subdirectory that only the perf recipe (`LIBDW_DIR`) and, since v2.9-r12, the strace recipe (`--with-libdw`) name.
The other dependants (bpftool, bcc, bpftrace, libbpf-tools, ltrace) see the same `include/` and `lib/` as before,
so none of them can pick up a libdw.

### bpftool 7.8.1 (no LLVM)
Sources checked:
| Source | Observed |
|---|---|
| github.com/libbpf/bpftool v7.8.1 | `bpftool-libbpf-v7.8.1-sources.tar.gz` (bundles the matching libbpf); upstream sha256 only for prebuilt binaries |
| AOSP platform/external/bpftool | ef58c558 (2024-12-20), v7.4.0; `-DBPFTOOL_WITHOUT_SKELETONS -DUSE_LIBCAP`, on device `-include linux/compiler.h` |
| AOSP platform/external/libbpf | 18f84302 (2025-03-05); `-DCOMPAT_NEED_REALLOCARRAY -include android/android.h` (`__poll_t`, which NDK r30 linux/types.h now defines) |
| Termux, TUR | no bpftool/libbpf. Unofficial github.com/NEURAX-FX/bpftool-termux-arm64 (pushed 2026-10-28) not evaluated |
| Alpine | bpftool from main/linux-tools 7.2.12; main/libbpf 1.8.0 (2 patches) |
| buildroot | bpftool v7.5.0, libbpf 1.6.2 |
| OpenWrt | bpftool 7.8.0, libbpf 1.8.0 |

Chosen approach:
- `qsort_r_decl.h` holds only a prototype, with the GNU argument order. It is added with `-include`.
- `make -C src CC AR HOSTCC=gcc HOSTAR=ar HOSTLD=ld LLVM_STRIP="$STRIP" SKIP_LLVM=1 SKIP_LIBBFD=1 SKIP_CRYPTO=1
  VMLINUX_BTF= feature-libcap=1 feature-zlib=1 feature-libelf=1 EXTRA_CFLAGS="$CFLAGS $CPPFLAGS -include
  qsort_r_decl.h" EXTRA_LDFLAGS="$LDFLAGS"`.
- Static, against libelf.a from elfutils, libcap.a and the NDK `libz.a`. No patches.
- CHECKSUM_SOURCE: upstream publishes no checksum for the sources tarball. The sha256 equals the GitHub release
  asset digest.
- Flavours (history): v2.0 shipped this NDK bpftool in lite and kept v1's Alpine bpftool with libLLVM (about
  172 MB) in full. v2.1-v2.2 shipped this NDK bpftool in both flavours, and the Alpine one is gone with the musl
  runtime; v2.3-r1 merges the flavours into one ZIP. Only JIT
  disassembly (`bpftool prog dump jited`, which needs LLVM or libbfd) and skeleton-based features are missing.
  `ndk/scripts/check.py` rejects a module without bpftool.

Why:
- `SKIP_LLVM`, `SKIP_LIBBFD` and `SKIP_CRYPTO` mean no LLVM, no libbfd and no libcrypto (signing).
- Skeletons need a host clang bootstrap and a `VMLINUX_BTF`. An empty `VMLINUX_BTF` builds without skeletons, the
  same as AOSP's `-DBPFTOOL_WITHOUT_SKELETONS`. That means no `prog profile` and no pid info in `map/prog show`
  [per survey].
- src/btf.c calls `qsort_r`, which is API 36. It is hidden by the API-35 headers but present in the static
  `libc.a`, so a prototype is enough and the code is unchanged.
- On older Android kernels BTF is usually absent, but `prog show`/`map show` still work as root [survey].

### LLVM 23.1.8, bcc 0.37.0 (symbol helpers), cereal 1.3.2 and bpftrace 0.27.1
Sources checked (2026-11-09):
| Source | Observed |
|---|---|
| github.com/bpftrace/bpftrace v0.27.1 | tag = commit `24e9fe60faff` (GitHub-verified signature). LLVM 18-23 accepted in Release builds; release binaries are a Nix build with LLVM 23 (flake.nix `defaultLlvmVersion = 23`); static CI (`.github/include/static.sh`, `docker/Dockerfile.static`) uses Alpine 3.22 with LLVM 18 static and `-DSTATIC_LINKING=ON -DBUILD_TESTING=OFF`. Static LLVM link (src/ast/CMakeLists.txt): `bpfcodegen coverage frontenddriver frontendhlsl frontendopenmp ipo irreader lto mcjit option orcjit` + `LLVM_TARGETS_TO_BUILD`, clang `libclang_static clangDriver clangFrontend clangCodeGen`. Only the BPF backend is initialised (codegen_llvm.cpp). Uses bcc only through `bcc_syms.h`, `bcc_elf.h`, `bcc_proc.h`. libbpf is the submodule at `85c0d575a447`. Has an `if(ANDROID)` branch for `STATIC_LINKING` |
| facebookexperimental/ExtendedAndroidTools | main `c80b92fb2da2` (2026-02-06): the only NDK bpftrace build found (v0.24.1, LLVM 18.1.8, NDK r27b, API 30). No patch files: host LLVM build of `llvm-config llvm-tblgen clang-tblgen`, target build with `LLVM_TABLEGEN`/`CLANG_TABLEGEN`, `LLVM_ENABLE_RTTI=yes`, `LIBCLANG_BUILD_STATIC=ON`, BPF-only targets in its static CI job; full libbcc (`-include strings.h`, `BPS_LINK_RT=OFF`); bpftrace `-DSTATIC_LINKING=ON -DBUILD_TESTING=OFF -DENABLE_MAN=OFF -DUSE_SYSTEM_LIBBPF=ON` |
| AOSP | no platform/external/bpftrace (404). external/bcc `8aa864777004` builds only `libbpf.c perf_reader.c bcc_zip.c` (no LLVM) |
| Termux | no bpftrace or bcc package (request termux-packages#27981). packages/libllvm 21.1.8: host tablegen stage, `LLVM_NATIVE_TOOL_DIR`, `LLVM_HOST_TRIPLE=aarch64-unknown-linux-android<API>`, RTTI on. Its `#undef CS`/`#undef SS` patches are for x86 NDK headers only |
| Alpine community/bpftrace, community/bcc | 0.27.1 with LLVM 20, system bcc 0.37.0 and libbpf; one patch for 32-bit `HAVE_DW_UNWIND` code (x86_64-only here) |
| buildroot package/bpftrace, bcc, llvm-project | bpftrace 0.27.0, LLVM 23.1.5 shared, glibc only; RTTI mandatory (bpftrace issue #1156); bcc patch for LLVM 23 touches only `src/cc/bcc_debug.cc` (not built here) |
| Nixpkgs pkgs/by-name/bp/bpftrace | 0.27.1, shared LLVM, system bcc/libbpf, `-DSYSTEM_INCLUDE_PATHS=<glibc>/include`; pkgsCross/pkgsStatic not evaluated [U] |
| llvm.org/docs/CMake.html | `LLVM_NATIVE_TOOL_DIR`: directory with native llvm-tblgen/clang-tblgen, no native sub-build is made |

Chosen approach:
- Builder: `ndk/Dockerfile` adds `g++` and `xxd` (same Debian snapshot, separate layer after the NDK). g++ builds
  LLVM's native tablegen tools; xxd is required by bpftrace's `cmake/Embed.cmake`.
- `llvm` (library recipe, nothing shipped): stage 1 builds `llvm-min-tblgen llvm-tblgen clang-tblgen` for the
  host with gcc/g++. Stage 2 cross-builds with the NDK cmake toolchain, `LLVM_NATIVE_TOOL_DIR` = stage 1,
  `LLVM_HOST_TRIPLE=aarch64-unknown-linux-android35` (as Termux), `LLVM_ENABLE_PROJECTS=clang`,
  `LLVM_TARGETS_TO_BUILD=BPF`, Release, `LLVM_ENABLE_RTTI=ON`, `LIBCLANG_BUILD_STATIC=ON`, `LLVM_ENABLE_PIC=ON`
  (with PIC off libclang is built static-only under the name `libclang`, and bpftrace links the target
  `libclang_static`, which exists only next to the shared one),
  `LLVM_DEFAULT_TARGET_TRIPLE=aarch64-unknown-linux-android35` (llvm/CMakeLists.txt sets the default triple to
  the host triple only if the native backend is in `LLVM_TARGETS_TO_BUILD`; with BPF alone it is empty, and
  bpftrace's libclang parse (no `-target`) and clang driver call fail on the phone with "unknown target triple
  'unknown'"; the host triple is what a native build of bpftrace gets), tools/utils/tests/benchmarks/examples/docs/bindings off, static analyzer, ObjC
  rewriter and plugins off, zlib/zstd/libxml2/libedit/libpfm/ffi/curl/telemetry off, no libLLVM dylib,
  `LLVM_PARALLEL_LINK_JOBS=2`. Installed into the private prefix only (headers, static libraries, CMake
  package files; the shared libclang/libclang-cpp built because of PIC are not used).
- `bcc` (library recipe): only upstream's `bcc-loader-static` sources (`bcc_syms.cc bcc_elf.c bcc_perf_map.c
  bcc_proc.c bcc_zip.c common.cc`, src/cc/CMakeLists.txt) compiled with the NDK compiler into
  `libbcc-loader-static.a`, plus `bcc_syms.h bcc_proc.h bcc_elf.h`. No LLVM, no clang frontend, no debuginfod;
  `-DHAVE_LIBLZMA` (liblzma from the xz recipe) so symbols in `.gnu_debugdata` (MiniDebugInfo, as in Android
  system libraries) are read. bpftrace's static link requires liblzma anyway (src/CMakeLists.txt; EAT adds
  `liblzma.a` by hand for the same reason). bpftrace's `LIBBCC_LIBRARIES`, `LIBBCC_BPF_LIBRARIES` and
  `LIBBCC_LOADER_LIBRARY_STATIC` all point to this archive; `common.cc`'s BTF calls resolve to bpftrace's libbpf.
  Patch `bcc/0001-vdso-image-in-a-memfd-on-android.patch` (written for this module): the copy of the vDSO that the
  symbolizer reads for `[vdso]` addresses in user stacks is a `memfd_create()` file instead of a mkostemp() file in
  `/tmp` (Android has none, so bpftrace left vDSO frames unnamed).
- `cereal`: header-only, `include/cereal` copied. Patch `0001-tuple-template-args-from-upstream.patch` is
  upstream commit `d81e2f7df7b3` (2026-03-06, not in a release): clang 19+ rejects `::template apply(`
  without template arguments, which bpftrace's `src/required_resources.cpp` instantiates.
- `bpftrace`: the libbpf submodule commit is an `EXTRA_SRCS` archive unpacked into `libbpf/`, built by
  bpftrace's own `cmake/FindLibBpf.cmake` with `BUILD_STATIC_ONLY=y` and the recipe's CFLAGS. CMake with the
  NDK toolchain, `-DSTATIC_LINKING=ON -DBUILD_TESTING=OFF -DENABLE_MAN=OFF -DENABLE_SYSTEMD=OFF
  -DENABLE_SKB_OUTPUT=ON` (libpcap recipe) `-DUSE_SYSTEM_LIBBPF=OFF`, LLVM/Clang CMake packages and the bcc,
  libelf, liblzma, cereal and libpcap paths from the private prefix; only the `bpftrace` target is built.
  `SYSTEM_INCLUDE_PATHS` keeps upstream's `auto` (it runs `clang-23` at run time if present, else falls back).
- Patch `ndk/patches/bpftrace/0001-android-static-link.patch` drops `-Wl,-Bdynamic` from the Android
  `STATIC_LINKING` branch so `-ldl -lm -lz` come from the NDK static archives: bpftrace calls neither
  `dlopen()` nor `getaddrinfo()`, so the static rule above applies.
- CHECKSUM_SOURCE: LLVM `.sig` verified with key `D574BD5D1D0E98895E3BF90044F2485E45D59042` (Tobias Hieta,
  releases.llvm.org/release-keys.asc); bpftrace: the tag archive is identical to the git tree of the
  GitHub-signed tag commit; bcc: GitHub release asset digest (no signature); cereal and the libbpf commit
  archive: no upstream checksum, sha256 recorded at pin time.

Why:
- LLVM 23 is the newest major bpftrace 0.27.1 accepts and the one its release binaries use; 23.1.8 is its
  latest point release. BPF is the only backend bpftrace initialises; clang is needed because bpftrace
  compiles its C stdlib and C definitions in-process (clang CodeGen, libclang C API).
- bcc's full library needs its own LLVM frontend (and an unreleased fix for LLVM 23); bpftrace uses only the
  symbol-resolution helpers, which upstream already builds LLVM-free as `bcc-loader-static`.
- bpftrace needs no runtime files: its stdlib, headers and libbpf headers are embedded in the binary.
- Since v2.5 the recipe also copies upstream's `tools/*.bt` (39 scripts of the same tarball; not `tools/old/`) to
  `/work/out/data/rt/bpftrace/share/bpftrace/tools/`, shipped as plain 0644 files in
  `$ALTDIR/share/bpftrace/tools/`; there is no wrapper per script.
- Kernels without `CONFIG_FUNCTION_TRACER` lack `available_filter_functions`. In 0.27.1
  (src/symbols/kernel.cpp, src/ast/passes/ap_probe_expansion.cpp) a missing file only warns, but kprobe names
  then never match; the code's documented bypass is `--unsafe` (skips the match for kprobes) or
  `--traceable-functions FILE` (a file in that format, which such a kernel cannot produce). Documented in the
  README rather than added to the wrapper, because `--unsafe` also enables destructive builtins.
  Without libdw, DWARF-based uprobe argument types are unavailable (BTF and C definitions still work);
  blazesym, libbfd disassembly and systemd are off.

### talloc 2.6.0 (library for mount.cifs)
Sources checked:
| Source | Observed |
|---|---|
| AOSP platform/external, LineageOS android_external_talloc | absent |
| buildroot package/libtalloc/libtalloc.mk | 2.4.4 waf-package: `--cross-compile --cross-answers=cache.txt --disable-stack-protector --hostcc=gcc`, `--disable-python`; cache file answers the run-time checks for glibc/musl |
| Termux | no talloc package |

Chosen approach:
- `./configure --prefix=/usr --disable-python --disable-rpath --cross-compile --cross-answers=cross-answers.txt
  --hostcc=gcc`, with `LDFLAGS` without `-static`, so waf's link tests use the API-35 `libc.so` stubs (waf does not
  read the generated CONFIG_SITE). The answers file in the recipe gives the 17 results for aarch64 bionic (uname,
  large file support, strtoll, strptime, C99 vsnprintf, shared mmap, mremap, no incoherent mmap, secure mkstemp);
  the recipe fails if waf adds an UNKNOWN entry.
- waf builds only a shared `libtalloc.so`, so the recipe compiles `talloc.c` and `lib/replace/replace.c` against
  waf's `bin/default/config.h` and archives them as `libtalloc.a`; it installs `talloc.h` and a written
  `talloc.pc`. No patches.
- CHECKSUM_SOURCE: `.asc` over the uncompressed tar, Samba Library Distribution Key
  `9147A339719518EE9011BCB54793916113084025`.

### cifs-utils 7.9 (mount.cifs)
Sources checked:
| Source | Observed |
|---|---|
| AOSP, LineageOS, Termux (packages/, root-packages/, x11-packages/) | absent |
| buildroot package/cifs-utils | 7.8, `--disable-pie --disable-man`, `-std=gnu11`, depends on libtalloc; no patches |
| OpenWrt packages net/cifs-utils | 7.7, `--disable-cifsupcall --disable-cifscreds --disable-cifsidmap --disable-cifsacl --disable-pam --disable-pie --disable-relro --disable-systemd --disable-man --without-libcap`, depends on libtalloc |
| Nix pkgs/by-name/ci/cifs-utils | 7.5; cross: `ac_cv_func_malloc_0_nonnull=yes ac_cv_func_realloc_0_nonnull=yes` |
| Alpine main/cifs-utils | 7.5 (v1 binary); APKBUILD not re-read (HTTP 403) |

Chosen approach:
- Deps: talloc, libcap (static). `LINKAGE=dynamic`: mount.cifs resolves the server name with `getaddrinfo`.
- `ndk/patches/cifs-utils/0001-bionic-compat.patch` adds `android_compat.{c,h}`: `addmntent()` and `getpass()`
  (as in musl 1.2.5, MIT), `_PATH_MNTTAB` (`/etc/fstab`, only read for non-root user mounts) and
  `_PATH_MOUNTED_LOCK`; `mtab_unusable()` treats bionic's `_PATH_MOUNTED` (`/proc/mounts` itself) like an mtab
  symlink, so mount.cifs never tries to lock or append to the kernel table; `cldap_ping.c` uses `memset()`
  instead of `bzero()`, which bionic removed.
- The recipe compiles `android_compat.c` into `compat/libandroidcompat.a` passed in `LIBS` (so configure's
  `getpass` check passes) and creates an empty `compat/libresolv.a` (Makefile.am hard-codes `-lresolv`; bionic
  has `res_query` in libc).
- `configure_std --disable-cifsupcall --disable-cifscreds --disable-cifsidmap --disable-cifsacl --disable-smbinfo
  --disable-pythontools --disable-pam --disable-systemd --disable-man --with-libcap=yes` (as OpenWrt, but with
  libcap so mount.cifs drops capabilities as upstream intends), `ac_cv_func_malloc_0_nonnull=yes
  ac_cv_func_realloc_0_nonnull=yes` (as Nix for cross), `make mount.cifs`.
- CHECKSUM_SOURCE: `.asc`, cifs-utils Distribution Verification Key `C699981A31F338706C817650DF5BA9D30642D5A0`.
- Licences: `COPYING` (GPL-3.0) and `LICENSE.musl-COPYRIGHT`, musl's `COPYRIGHT` (MIT, Rich Felker et al.) for
  the musl-derived `android_compat.c`, from the musl 1.2.5 release tarball (pinned by sha256; only `COPYRIGHT`
  is used, the same file as at tag v1.2.5).

Why: v2.0 left mount.cifs on Alpine because of talloc and the missing addmntent/getpass. talloc is kept (it is
used by the DFS cldap ping in `resolve_host`), not patched out. Many Android kernels lack `CONFIG_CIFS`.

## v2.4 additions

### dropbear 2026.95 (dropbear, dbclient/ssh, scp, dropbearkey, dropbearconvert; dynamic)
Sources checked (2026-11-09):
| Source | Observed |
|---|---|
| AOSP external/dropbear | a34ddbe3819bc465968f3676c734b405e655f8b7 (2012-03-21), 0.49-era import, Android.mk |
| Termux packages/dropbear | 2026.94; `--disable-syslog --disable-utmp --disable-utmpx --disable-wtmp --disable-static ac_cv_lib_crypt_crypt=no`, `MULTI=1 SCPPROGRESS=1`, termux-auth instead of crypt(). Patches: common-session.c and svr-auth.c (single user, shell under the prefix, no /etc/shells check), default_options.h (paths under the prefix, port 8022), gensignkey.c (rename() instead of link()), sshpty.c (/dev/ptmx, no pty chown), loginrec.c, svr-chansession.c, svr-agentfwd.c, svr-authpasswd.c, svr-session (logcat), sysoptions.h, compat.c, Makefile.in. authorized_keys stays ~/.ssh with pw_dir forced to Termux's HOME by its NDK pwd.h patch. Commit 4e132cc744b8f8996f647ac9e6318f94ae1393e6 |
| LineageOS | android_external_dropbear 0.53.1 (07accded, 2011) |
| buildroot | 2026.94, no patches; options written to localoptions.h (`DROPBEAR_SVR_PASSWORD_AUTH 0` without crypt) (cdd3776b) |
| OpenWrt package/network/services/dropbear | 2026.94-r3, PKG_HASH equals the release; `--enable-bundled-libtom`, options in localoptions.h; 100-pubkey_path (root uses /etc/dropbear/authorized_keys), 110-change_user and others (3d5a743f) |
| Alpine main/dropbear | 2026.94; utmps, sftp-server path, ssh_config (2ad69f6f) |
| Nix | 2026.94; paths via -D CFLAGS, pass-path.patch (10c2208b) |

Chosen approach:
- `LINKAGE=dynamic`. `localoptions.h` (written by the recipe): host keys and pid file in `/data/local/dropbear/`,
  `DROPBEAR_SVR_PASSWORD_AUTH 0`, `DROPBEAR_SVR_PAM_AUTH 0`, public-key auth on, X11 forwarding and MOTD off,
  `DROPBEAR_PATH_SSH_PROGRAM` = `$ALTDIR/libexec/dbclient` (scp), `DEFAULT_PATH`/`DEFAULT_ROOT_PATH` = bionic's
  `_PATH_DEFPATH` (from the NDK `<paths.h>`, contains `/system/bin`).
- `configure_std --disable-static --enable-bundled-libtom --disable-pam --disable-shadow --disable-lastlog
  --disable-utmp --disable-utmpx --disable-wtmp --disable-wtmpx --disable-loginfunc --disable-pututline
  --disable-pututxline` (dropbear's `--enable-static` means fully static programs), `make PROGRAMS="dropbear dbclient
  dropbearkey dropbearconvert scp"`; separate programs, not the multi-call binary.
- Patch `dropbear/0001-android-paths-shell-and-client-keys.patch` (written for this module, header lists each change):
  `authorized_keys` directory default (`-D`) `/data/local/dropbear` for every user; permission check of the file and
  its directory only (`/data` is owned by system; since 2026.95 upstream starts the check at failure, so the
  Android block sets success first); login shell `/system/bin/sh` without /etc/shells; dbclient
  known_hosts and `id_dropbear` in `$HOME/.ssh`, or `/data/local/dropbear` when HOME is unset, `/` or not
  writable; a `getpass()` for bionic (client password and keyboard-interactive auth).
- No gensignkey patch (Termux's gensignkey.c.patch at 4e132cc7, a `rename()` in place of `link()`, was applied
  until v2.8-r1): upstream writes the key file directly when the hard link is refused with EPERM, EACCES or ENOSYS,
  and like the link that write does not replace an existing key file, which the rename did.
- Wrapper: as root and without `-r`, `dropbear` runs `mkdir -p -m 700 /data/local/dropbear` and adds `-R`
  (keys generated on the first connection). The module starts nothing.
- CHECKSUM_SOURCE: `.asc`, Dropbear SSH Release Signing key `F7347EF2EE2E07A267628CA944931494F29C6773`.
- Licences: `LICENSE` (Matt Johnston's MIT and the notes on the other parts), `libtomcrypt/LICENSE` and
  `libtommath/LICENSE`, and `LICENSE.source-notices`: the header notices of the linked files whose licence is only in
  their own header (OpenSSH's scp, atomicio, loginrec, progressmeter, fake-rfc2553 and the strlcpy/strlcat code,
  BSD-2-Clause and BSD-3-Clause; libcrux ML-KEM and other MIT files), collected at build time; a listed file without
  a notice stops the build.

Why: Android has no per-user home directories with `.ssh`, no usable `pw_shell`, no `/etc/shells`, no shadow
passwords or `crypt()`, and no `getpass()` in bionic. One root-owned directory under `/data/local` keeps host keys
and `authorized_keys` out of the read-only `/system` and out of `/data/adb`. Termux's single-user patches do not fit
a root server that can log in as any Android user, and its gensignkey.c rename() is no longer applied (see above).

### libnl 3.12.0 (library for iw, nfs-utils and bmon) and iw 6.17 (static)
Sources checked (2026-11-09):
| Source | Observed |
|---|---|
| AOSP external/libnl | 3.10.0 (8208b7200aaaf1b6c610610a8bea4569f082bd85), Android.bp `-D_BSD_SOURCE -D_GNU_SOURCE` |
| AOSP external/iw | 5.16 (524dd05bfafe163816b254f5589dea551c9da224), `-DCONFIG_LIBNL20`, `-Wl,--no-gc-sections`, shared libnl |
| Termux packages/libnl | 3.12.0, `--disable-pthreads --enable-cli`, `-Dsockaddr_storage=__kernel_sockaddr_storage`, own getsubopt; patches socket.h, include-linux-private-linux-in.h, nf-log/nf-monitor/nf-queue/nl-monitor (`<sys/select.h>`) (commit e42e9fe7bbcc8b62c8a23fad5b92291752190c08) |
| Termux root-packages/iw | 6.17, no patches, no flags (master 57bf2145) |
| LineageOS | libnl 3.7.0 (lineage-21.0); no iw |
| buildroot | libnl 3.12.0 (2 musl patches), iw 6.17 no patches (cdd3776b) |
| OpenWrt | libnl 3.12.0-r2, iw 6.17-r1 against libnl-tiny, PKG_HASH equals both releases (3d5a743f) |
| Alpine | libnl3 3.12.0 (musl patch), iw 6.17 (2ad69f6f) |
| Nix | libnl 3.12.0, iw 6.17 (10c2208b) |

Chosen approach:
- libnl: `CFLAGS+=-Dsockaddr_storage=__kernel_sockaddr_storage`, `configure_std --disable-cli --disable-debug
  --disable-pthreads`, `make`, install the static libraries, headers and .pc files. Patch
  `libnl/0001-private-headers-bionic-from-termux.patch`: Termux's socket.h.patch and
  include-linux-private-linux-in.h.patch at e42e9fe7, unchanged. CHECKSUM_SOURCE: `.sig`, Thomas Haller key
  `67DA3FAEBAE276BA58FC6CE314F18A98993AECD5` (expired 2025; signature made with it), and the release `.sha256sum`.
- iw: `make CC=... PKG_CONFIG="pkgconf --static" LDFLAGS="... -Wl,-z,nostart-stop-gc"`. No patches.
  CHECKSUM_SOURCE: kernel.org `iw-6.17.tar.sign` over the uncompressed tar, Johannes Berg key
  `C0EBC440F6DA091C884D8532E0F373F37BF9099A`.

Why: libnl's private copies of kernel headers clash with bionic's `<sys/socket.h>`/`<arpa/inet.h>`; bionic has
pthreads in libc, so configure's `-lpthread` probe fails (`--disable-pthreads`, as Termux; iw is single-threaded).
iw finds its command table through `__start___cmd`/`__stop___cmd`; lld's default start-stop-gc drops that section
under `--gc-sections` (AOSP links iw with `--no-gc-sections` instead). iw resolves no host names, so it is static.
On devices that ship `/system/bin/iw`, the installer renames the wrapper to `iw-ng`.

### gdbserver (GNU gdb 18.1, dynamic)
Sources checked (2026-11-09):
| Source | Observed |
|---|---|
| AOSP toolchain/gdb | gdb-8.3 and gdb-9.2 (234e271db36e2a8be022f7a4bbabfa1623a6ae9a, 2020); Android changes in 76f55a3e2a75; prebuilts/gdb/linux-x86 removed 2021-06-24 |
| Termux packages/gdb | 18.1; gdbserver built in the gdb tree and split into a subpackage; patches gdbserver-configure (auxv types on Android), gdbsupport-eintr.h, gdbsupport-pathstuff.cc, gdbsupport-signals-state-save-restore.cc, gdbsupport-job-control.cc, others for gdb itself (commit eb1c6b3abce4979882df8d61328f0124e44adbe4) |
| LineageOS | no android_external_gdb |
| buildroot | gdb up to 17.1; gdbserver-only `--enable-gdbserver --disable-gdb`, `--disable-inprocess-agent` when static (cdd3776b) |
| OpenWrt package/devel/gdb | 16.3, separate gdbserver package (3d5a743f) |
| Alpine main/gdb | 16.3 (2ad69f6f) |
| Nix | 17.2 (10c2208b) |

Chosen approach: `LINKAGE=dynamic`, `-D_FORTIFY_SOURCE` removed from CFLAGS, out-of-tree `../configure` with
`--disable-gdb --enable-gdbserver --disable-inprocess-agent --disable-sim --disable-gprofng --disable-ld
--disable-gas --disable-binutils --disable-gold --disable-libctf --disable-readline --disable-libdecnumber
--disable-werror --disable-unit-tests --without-zstd --without-debuginfod`, `LDFLAGS=... -static-libstdc++`,
`make all-gdbserver`. Patches 0001-0004: Termux's gdbsupport-eintr.h, gdbsupport-pathstuff.cc (with
`/data/local/tmp` and `/system/bin/sh`), gdbserver-configure and gdbsupport-signals-state-save-restore.cc at
eb1c6b3a. CHECKSUM_SOURCE: `.sig`, Joel Brobecker key `F40ADB902B24264AA42E50BF92EDB04BFF325CF3` (GNU keyring).

Why: gdbserver `HOST:PORT` resolves names, so it is dynamic; libc++ is static. gnulib's glibc `cdefs.h` redefines
`__bos()` with glibc's `__USE_FORTIFY_LEVEL`, which bionic's FORTIFY headers then fail to compile. bionic's FORTIFY
`open` overloads break `handle_eintr` template deduction. gdbserver starts the inferior through `$SHELL` or
`/bin/sh`. The in-process agent is a shared library and is not shipped.

### ltrace 0.8.1 (dynamic)
Source: upstream ltrace with the aarch64 backend (`sysdeps/linux-gnu/aarch64`), <https://gitlab.com/cespedes/ltrace>
tag `0.8.1` (commit 7ef6e6097586b751cce298c256a919404dab259d, 2025-09-16); 0.7.3 has no aarch64 support.

Sources checked (2026-11-09):
| Source | Observed |
|---|---|
| AOSP external/ltrace | 0.7.91 (2cfdbc9216025057bb8bd2abe20fbe8163473e32, 2016), Android.mk, `PKGDATADIR=/system/etc/` |
| Termux packages/ltrace | 0.8.1 from the same GitLab archive and sha256; `--disable-werror --without-libunwind ac_cv_host=$ARCH-generic-linux-gnu`, `./autogen.sh`; patches ltrace-elf.c, sysdeps-linux-gnu-proc.c, reallocarray (API < 29 only) (commit 7248767d3e704ecf76d7c722f1857ddb6623fbb0) |
| LineageOS | android_external_ltrace, branches up to staging/cm-14.0 |
| buildroot | 0.8.1 from GitLab, aarch64 allowed; 2 patches (cdd3776b) |
| OpenWrt | absent |
| Alpine main/ltrace | 0.7.3 with ltrace_aarch64.patch (2ad69f6f) |
| Nix | 0.8.1 (10c2208b) |

Chosen approach: `DEPS="elfutils"` (the static libelf of the bpftool phase). `./autogen.sh`;
`ac_cv_host=aarch64-unknown-linux-gnu ac_cv_lib_supcpp___cxa_demangle=no ac_cv_lib_stdcpp___cxa_demangle=yes
configure_std --datadir=/system/etc/android-linux-tools/share --sysconfdir=/system/etc/android-linux-tools/etc
--with-libelf=$DEPROOT --without-libunwind --without-elfutils --disable-werror LIBS=-lz`,
`make libstdcxx_LIBS=-l:libc++abi.a`. The prototype files (`make install-dist_pkgdataDATA`) are staged as
`$ALTDIR/share/ltrace`. Patches 0001 (ltrace-elf.c) and 0002 (proc.c: skip linker64, `[vdso]` and the main
program in the bionic link map, resolve bare sonames): Termux's at 7248767d, unchanged. CHECKSUM_SOURCE: no
upstream signature or checksum; sha256 pinned at download, equal to Termux's.

Why: configure accepts only linux-gnu/uclibc/musl host systems; the Linux backend is the one bionic needs once the
link-map walk is patched. `__cxa_demangle` (`-C`) comes from the NDK's static libc++abi instead of
`libc++_shared.so`. Without libdw/libunwind there is no `-w` backtrace.

### fio 3.43 (dynamic)
Sources checked (2026-11-09):
| Source | Observed |
|---|---|
| AOSP external/fio | removed 2018 (ace079c5a11bcba2ca90b787efc102cefd20bc22) |
| Termux root-packages/fio | 3.43 (GitHub tag tarball), no configure flags, libandroid-shmem dependency; patches configure (unknown options), Makefile (version), fix-hardcoded-path (master 57bf2145) |
| LineageOS | android_external_fio, branches up to staging/cm-14.0 |
| buildroot | 3.42, `--disable-native --cc --extra-cflags` (cdd3776b) |
| OpenWrt packages utils/fio | 3.42-r1, `--disable-{numa,rdma,rados,http,rbd,gfapi,lex,pmem,native,shm,optimizations,tcmalloc}` (1cc5d4c5) |
| Alpine community/fio | 3.43, `--disable-native` (2ad69f6f) |
| Nix | 3.42 (10c2208b) |

Chosen approach: `LINKAGE=dynamic`. `./configure --prefix=/usr --cc=$CC --extra-cflags="$CFLAGS $CPPFLAGS"
--extra-ldflags="$LDFLAGS -Wl,--as-needed" --disable-native --disable-shm --disable-optimizations --disable-gfapi
--disable-rados --disable-rbd --disable-http --disable-pmem --disable-libnfs --disable-xnvme --disable-isal
--disable-libblkio --disable-libzbc --disable-tcmalloc --disable-dfs --disable-numa --disable-rdma`, `make fio`. No
patches. CHECKSUM_SOURCE: `.asc`, Jens Axboe key `C0FC392DCADE26D975FA5E4AF7D358FB2971E0A6`.

Why: configure detects `targetos=Android` from `__ANDROID__`. bionic has no SysV shared memory and fio's ashmem
emulation needs `/dev/ashmem` or `ASharedMemory_create`; with `--disable-shm` (as OpenWrt) fio runs jobs as
threads. `--as-needed` drops the `-llog` the Makefile adds for Android (unused). The net engine resolves host
names, so fio is dynamic. The status file goes to `$TMPDIR` (set by the wrapper).

## v2.5 additions

Sources checked (2026-11-09): termux-packages at `57bf2145ca743a9a639ccc59cecbac9a5756ca25` (packages/binutils,
packages/dtc, packages/patchelf; no erofs-utils, squashfs-tools or fatrace package), AOSP
platform/external/squashfs-tools main `33469ab3363ab75399f05818a70f00a5abae7a78`, and the upstream build files of each
package.

### GNU binutils 2.47 (objdump, nm, addr2line, readelf, strings; static)
| Source | Observed |
|---|---|
| Termux packages/binutils | 2.47, `--disable-gprofng --enable-plugins --disable-werror --with-system-zlib --enable-new-dtags`, `development=false` in bfd/development.sh; the programs that clash with LLVM's are renamed `g<name>` |

Chosen approach: `development=false` in `bfd/development.sh` (as Termux). Out-of-tree `../configure` with the common
flags plus `--target=aarch64-linux-android --disable-gdb --disable-gdbserver --disable-gas --disable-ld --disable-gold
--disable-gprof --disable-gprofng --disable-sim --disable-libctf --disable-werror --disable-plugins --with-system-zlib
--without-zstd --without-debuginfod --without-msgpack --disable-libdecnumber --disable-readline --disable-pgo-build`;
`make configure-binutils all-libiberty all-bfd all-opcodes all-libsframe`, then
`make -C binutils objdump nm-new addr2line readelf strings objcopy strip-new size ar cxxfilt elfedit LDFLAGS="$LT_LDFLAGS"` (libtool `-all-static`). `nm-new`
is installed as `nm`. No patches. CHECKSUM_SOURCE: `.sig`, Nick Clifton key `3A24BC1E8FB409FA9F14371813FCEF89DD9E3C4F`.

Why: only these programs are wanted, and the aarch64 ELF target is the default target of an
`aarch64-linux-android` build (bfd's `elf64-littleaarch64` and the aarch64 disassembler in opcodes).
`LT_LDFLAGS` is passed to the program link only: in the top-level make it reaches the sub-configures, whose link
tests then fail (`-all-static` is a libtool flag). The wrappers keep the plain names; the installer renames
them to `<name>-ng` where the device has `readelf`, `strings`, `nm`, ... (`customize.sh`, no per-tool rule).

### patchelf 0.19.3 (static)
| Source | Observed |
|---|---|
| Termux packages/patchelf | 0.19.3 from the GitHub tag archive, `./bootstrap.sh`, links the shared libc++ |

Chosen approach: the release tarball (configure included), `configure_std` with `LDFLAGS+=-static-libstdc++`, `make`.
No patches. CHECKSUM_SOURCE: no upstream signature; the sha256 equals the GitHub release asset digest; tag
`0.19.3` = commit `2b4b49d36b62690860414dd127f567be4f1f3208` (GitHub-verified signature).

### dtc 1.8.1 (dtc, fdtdump, fdtget, fdtput, fdtoverlay; static)
| Source | Observed |
|---|---|
| Termux packages/dtc | 1.8.1 (git.kernel.org snapshot), meson `-Dtests=false -Dtools=true` |

Chosen approach: upstream's Makefile, `make CC AR EXTRA_CFLAGS LDFLAGS NO_PYTHON=1 NO_YAML=1 NO_VALGRIND=1
STATIC_BUILD=1 dtc fdtdump fdtget fdtput fdtoverlay` (`STATIC_BUILD=1` links the utilities against `libfdt.a`
instead of `libfdt.so`). No patches. The licence texts are the files `GPL`, `BSD-2-Clause` and `README.license`,
which the build driver's licence patterns do not match, so the recipe copies them as `LICENSE.*`.
CHECKSUM_SOURCE: kernel.org `dtc-1.8.1.tar.sign` over the uncompressed tar, David Gibson signing subkey
`3BE74DB14E04DF25D45D12B6CD0245DBBA31D867` (primary `BB38B1154955BA147D239FB6FC2A7DC16C4E2157`).

### erofs-utils 1.9.4 (mkfs.erofs, fsck.erofs, dump.erofs; static)
Upstream publishes no release tarball; the recipe uses the git.kernel.org snapshot of tag `v1.9.4` (tag object
`20ca6747ae03043895a3120c1ea3c863a573213a`, commit `f36cadb5c563995ab3aa8572a60ed6b721b9557d`), sha256 recorded at pin
time (two downloads gave the same sha256).

Chosen approach: `DEPS="zstd xz lz4"`, `./autogen.sh`, `configure_std --enable-lz4 --enable-lzma --with-zlib
--with-libzstd --without-uuid --without-selinux --disable-fuse --without-libdeflate --without-qpl --without-xxhash
--disable-multithreading zlib_CFLAGS=" " zlib_LIBS=-lz`, `make LDFLAGS="$LT_LDFLAGS"`. No patches. Licence texts:
`COPYING` and `LICENSES/{GPL-2.0,MIT}` (copied as `LICENSE.*`).

Why: the NDK has `libz.a` but no `zlib.pc`, so the pkg-config check gets its variables directly. The
multi-threaded build requires a separate libpthread (`AC_CHECK_LIB(pthread, pthread_mutex_lock)`), which bionic
does not have. Without libuuid mkfs.erofs generates the UUID itself.

### squashfs-tools 4.7.5 (mksquashfs, unsquashfs; static)
| Source | Observed |
|---|---|
| AOSP external/squashfs-tools | 33469ab3 (2024-12-19); its restore.c calls `pthread_cancel()` as upstream does |

Chosen approach: `DEPS="zstd xz lz4"`; in `squashfs-tools/`, `make CC EXTRA_CFLAGS EXTRA_LDFLAGS GZIP_SUPPORT=1
XZ_SUPPORT=1 LZ4_SUPPORT=1 ZSTD_SUPPORT=1 LZO_SUPPORT=0 LZMA_XZ_SUPPORT=0 XATTR_SUPPORT=1 mksquashfs unsquashfs`, with
an empty `libpthread.a` on the library path (the Makefile links `-lpthread`; bionic has pthreads in libc). Patch
`squashfs-tools/0001-mksquashfs-android-pthread-cancel.patch` (written for this module): bionic has no
`pthread_cancel()`; on Android mksquashfs.h maps it to a SIGUSR2 sent with `pthread_kill()` whose handler calls
`pthread_exit()`, so the cancelled thread runs its cleanup handlers (the idle writer thread after the last write,
and every worker thread when an append is interrupted). Unlike cancellation the signal ends the thread wherever it
is: the idle writer is waiting on a queue with a mutex of its own, so the end of a run is not affected; when an
interrupted append cancels busy workers, a thread can end while holding a lock and the restore can hang (README). CHECKSUM_SOURCE: no upstream
signature (tag `4.7.5` is an unsigned tag object, commit `708c59ae80853b0845017c33b42e56061cc546cd`); the sha256
equals the GitHub release asset digest.

### fatrace 0.20.0 (static)
Chosen approach: GitHub tag archive (tag object `35430b795e952aa2877f56838aecc8fbee254de5` with a GitHub-verified
signature, commit `793b81894ee442d5b1c8fdeb1270ecd4e41b32c4`). bionic has no `<sys/fanotify.h>`: the recipe writes
`compat/sys/fanotify.h` (the uapi `<linux/fanotify.h>`, syscall wrappers for `fanotify_init`, `fanotify_mark` and
`open_by_handle_at`, and glibc's `struct file_handle`), `make CC CFLAGS="... -I$PWD/compat -Wall" LDFLAGS fatrace`
(upstream's `-Werror` dropped). No patches.

### eCapture 2.12.2 (ecapture; static)
Sources checked: upstream v2.12.2 (`Makefile`, `variables.mk`, `functions.mk`, `builder/Makefile.release`,
`docs/compilation.md`, `docs/agent/build-test.md`, `.github/workflows/release.yml`). Termux, AOSP: absent.
- docs/compilation.md, "Build an arm64 Android non-CO-RE artifact on Linux": `KERN_HEADERS=<configured kernel source>
  ANDROID=1 TARGET_ARCH=arm64 make nocore`. The release workflow builds the Android tarball with `make` (CO-RE and
  non-CO-RE objects) against Ubuntu's `linux-source` after `make ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-
  prepare`, with clang/llc 14 for BPF and `aarch64-linux-gnu-gcc` for cgo and a static PIE (glibc).
- `ANDROID=1` selects the `ecap_android` build tag and the BPF targets `boringssl_*`, `openssl_*`, `gotls` and `bash`
  (no zsh, GnuTLS, NSPR, MySQL or PostgreSQL modules). go.mod requires Go 1.26 or newer.

Chosen approach (as upstream's Android release: CO-RE and non-CO-RE objects in one binary):
- Go 1.27.3 from the builder image (`GOTOOLCHAIN=local`). Go modules: `GOFLAGS=-mod=readonly`,
  `GOMODCACHE=.work/ndk/dl/go-mod` (next to the other downloads, kept by `--clean`), `GOSUMDB=sum.golang.org`.
  `go mod download` runs with `GOPROXY=off` first; only if modules are missing it runs again with
  `GOPROXY=https://proxy.golang.org`, which checks every module against go.sum and the checksum database; then
  `go mod verify`. All later Go commands run with `GOPROXY=off`, so a rebuild with that cache is offline.
- Kernel headers: linux 6.18.69 (`EXTRA_SRCS`, kernel.org `linux-6.18.69.tar.sign` over the uncompressed tar, Greg
  Kroah-Hartman key `647F28654894E3BD457199BE38DBBDC86092693E`), `make ARCH=arm64 LLVM=1 HOSTCC=gcc defconfig` and
  `prepare` with the NDK's clang/lld/llvm tools.
- `make ANDROID=1 TARGET_ARCH=arm64 KERN_HEADERS=... KERNEL_HEADER_GEN=true KERN_RELEASE=6.18.69
  CMD_CLANG=ecap-clang CMD_LLC=<shim> CMD_STRIP=llvm-strip CMD_BPFTOOL=true CMD_CC=$CC CMD_AR=llvm-ar CLANG_VERSION=21
  SNAPSHOT_VERSION=v2.12.2 IGNORE_LESS52="-ignore '.*_less52\.o' -modtime $SOURCE_DATE_EPOCH" assets`: 26 CO-RE
  objects (`-target bpfel` with `kern/bpf/arm64/vmlinux.h` from the source) and 26 non-CO-RE objects (against the
  kernel headers), both in one go-bindata asset. go-bindata (shuLhan v4.0.0) stores each object's mtime in the asset
  (`release.go:257`), compiled into the program as constants; `-modtime` (`release.go:267-268`), passed through the
  `IGNORE_LESS52` variable that `Makefile:225` hands to go-bindata (upstream's arm64 value `-ignore '.*_less52\.o'`,
  `variables.mk:105`, kept), sets them all to `SOURCE_DATE_EPOCH`, and the recipe fails if any asset has another
  time. Without it every build embedded its own build times.
  `ecap-clang` is the NDK clang with `-ffile-prefix-map` (the objects' BTF line info contains source paths); the NDK
  has no `llc`, so the shim compiles the LLVM IR from stdin with `clang --target=bpf -O2 -c -x ir -` (llc's default
  is -O2). `CLANG_VERSION`: variables.mk cannot parse the NDK clang banner. `KERNEL_HEADER_GEN=true`: the headers
  are prepared above. bpftool is not used for arm64.
- libpcap from the libpcap recipe (`DEPS="libpcap"`) is copied to `.build/ecap_android-arm64/libpcap/libpcap.a`, so
  the Makefile's submodule build (lib/libpcap is not in the tag archive) is skipped.
- The program: upstream's gobuild command for the `build` target (`-trimpath -mod=readonly -tags
  'ecap_android,netgo,ebpfassets,dynamic'`, `GitVersion=ecap_android_arm64:v2.12.2:6.18.69` (upstream puts the build
  host's `uname -r` there; here the release of the kernel headers), `ByteCodeFiles=all`, `-linkmode=external`) with `GOOS=linux GOARCH=arm64`, `CC` = the NDK clang for API 35,
  `-buildmode=exe` and `-extldflags "$LDFLAGS"` (`-static`) instead of a static PIE. Go's runtime/cgo links
  `-lpthread` (an empty `libpthread.a`) and, for `__ANDROID__`, calls `__android_log_vprint` on a fatal cgo error;
  liblog has no static library, so a no-op stub is linked (the message is printed to stderr first).
- Licences: eCapture's `LICENSE` (Apache-2.0), the licence files of every linked Go module (`go list -deps`, copied
  as `LICENSE.go-<module>-<file>`), Go's `LICENSE` (`LICENSE.golang-toolchain`) and the kernel's `COPYING` with the two texts it
  points to, `LICENSES/preferred/GPL-2.0` and `LICENSES/exceptions/Linux-syscall-note` (the BPF objects are built
  from its headers and declare `Dual MIT/GPL`). `github.com/gojue/ecapture_decryptor` v1.4.7 is
  proprietary with an "eCapture Integration Exception" that allows compiling, linking and redistributing it as part
  of eCapture binaries if its notices are kept (its `LICENSE`, `LICENSE-BINARY` and `COPYRIGHT` are shipped);
  `github.com/jschwinger233/elibpcap` v1.1.0 declares no licence: no licence file and no licence notice in the
  module or in its repository at tag `v1.1.0` (commit `ff7fa218d831353f09f04aa019af00d417586361`, read 2026-11-24);
  `LICENSE.go-github.com_jschwinger233_elibpcap-NO-LICENCE-DECLARED.txt` says so in the module. Any other linked Go
  module without a licence file stops the build.
- CHECKSUM_SOURCE: tag `v2.12.2` = commit `144c1fc5dd955aa515de861592760a506d1617b7` (GitHub-verified signature);
  GitHub tag archive, sha256 recorded at pin time.

- Run-time selection (upstream, unchanged): with the default `--btf=0` (auto), `internal/probe/bytecode/selector.go`
  calls `IsEnableBTF()` (`pkg/util/ebpf/bpf.go`: `/sys/kernel/btf/vmlinux`, else `CONFIG_DEBUG_INFO_BTF=y` in
  `/proc/config.gz`, `bpf_ecandroid.go`) and loads the `_core.o` objects when the kernel has BTF, else the
  `_noncore.o` ones; `--btf=1`/`--btf=2` force one set.

Why: non-CO-RE objects carry the struct offsets of the kernel headers they were built against, so they are
correct only for kernels with the same layout; CO-RE objects are relocated against the running kernel's BTF.
Upstream's Android release therefore embeds both (docs/compilation.md also documents a `nocore`-only build). The
NDK clang and bionic replace upstream's glibc cross compiler as for every other tool; the static non-PIE link is
the tree's static rule (`check.py` requires `statically linked`). eCapture resolves no host names (`netgo`).

## v2.6 additions

Sources checked (2026-11-10): termux-packages at `fa5d6fcc05dad7885a6cfc5c7f2925c93ef05224` (packages/ripgrep, fd, fzf,
ncdu, picocom, rizin, git, libtirpc, libllvm, libprotobuf, brotli, pcre2; root-packages/nfs-utils; no bcc or
libbpf-tools package) and, for android-tools, at `a45b6a4948f9098c21af75af9710c1edf81ba02e`; buildroot at
`0f4bdcea832f698eb0dc929c8c73ea82cea35ac7` (package/nfs-utils, libtirpc, picocom, ncdu, git, android-tools, ripgrep,
fd, bcc); Alpine aports (GitHub mirror) at the master of that day (main/nfs-utils, libtirpc, git, lldb;
community/android-tools, ripgrep, fd, picocom, bcc); OpenWrt packages at `bc1d35804a3993c66c48e8f97415ec4ec6523c28`
(net/nfs-kernel-server, libs/libtirpc, utils/picocom, utils/ncdu, utils/ripgrep, net/git); AOSP `platform/external`
(bcc `8aa864777004a92873c2e9d863bf107eb53ac495`, protobuf, brotli, pcre present; no libtirpc, nfs-utils, picocom, fzf,
ripgrep or git project); and the upstream build files of each package.

### More programs of recipes that already existed
The recipes build the same source trees with the same configure flags; only the make targets, `install_bin` lines
and `ndk/tools.tsv` rows are new, except where noted.
- util-linux 2.42.4: `nsenter`, `unshare`, `lsns`, `losetup`, `dmesg`, `wipefs`, `fallocate`, `zramctl`, `taskset`,
  `chrt`, `ionice`, `prlimit`, `rfkill`, `hexdump`, `script`. Three needed changes:
  - `script`: configure enables it only when `openpty()` is found in libutil; bionic has `openpty()` in libc, so an
    empty `libutil.a` is put on the link path (the same device as the empty `libpthread.a` of other recipes).
  - `chrt` (patch 0003): bionic's `<sched.h>` defines `struct sched_attr` at every API level and declares
    `sched_setattr()`/`sched_getattr()` from API 37; util-linux's fallback redefines the struct. The patch uses the
    kernel struct and `syscall()` wrappers.
  - `nsenter` (patch 0004): bionic has no `struct file_handle`, `name_to_handle_at()` or `open_by_handle_at()` (used
    for namespace IDs); the patch defines the kernel ABI struct and calls the syscalls.
  - `nsenter` and `unshare` are installed as `nsenter-ng` and `unshare-ng` (fixed names, like `ip-ng`): `check.py`
    refuses wrappers with names of its static list. The other names are renamed by the installer only where the
    device has the command.
  - The recipe also installs libuuid (header and static library) for nfs-utils (and gptfdisk since v2.9).
- libcap 2.78: `getcap`, `setcap`. libcap-ng 1.0: `pscap`, `netcap`, `filecap` (`make -C utils` with
  `-all-static`).
- e2fsprogs 1.47.4: `debugfs`, `dumpe2fs`, `e2image`, `filefrag`. f2fs-tools 1.17.0: `mkfs.f2fs`, `f2fs_io`, and
  `resize.f2fs`/`sload.f2fs`, which are the fsck.f2fs program under another name (upstream installs links; the mode
  is chosen by `argv[0]`; hardlinks made at install, as for `dump.f2fs`). Built `--without-selinux`: sload.f2fs sets no
  labels.
- iproute2 7.3.0: `nstat`, `ifstat`, `lnstat` (misc), `genl`, `devlink` (two more `SUBDIRS`), `rtmon` (ip). Dynamic
  like `ip`. History files: upstream's default is `/tmp/.nstat.u<uid>` (`misc/nstat.c:656-660`) and
  `P_tmpdir/.ifstat.u<uid>` (`misc/ifstat.c:948-958`, `/tmp/` in the NDK headers), and Android has no `/tmp`. When
  `NSTAT_HISTORY`/`IFSTAT_HISTORY` is unset, the wrappers set it: for root to a file in the root-only
  `/data/local/android-linux-tools/tmp` (left unset if that directory cannot be made or used, never
  `/data/local/tmp`), for other users to the upstream file name under `$TMPDIR`. `ifstat -x`/`--extended` keeps one
  history file per statistics type upstream, so its wrapper leaves `IFSTAT_HISTORY` unset then.
- BIND 9.20.32: `nslookup`, `delv`, `nsupdate`. `delv` needs the generated `bind.keys.h` (`make bind.keys.h` in the
  top directory). nslookup shares dighost.c with dig and uses `ALT_DNS_SERVERS` through patch 0002. delv and nsupdate
  read resolv.conf through `irs_resconf_load()` (lib/dns/resconf.c), which falls back to `::1`/`127.0.0.1`; patch
  0003 makes that fallback take the servers of `ALT_DNS_SERVERS` first. All three rows have the `dnsenv` flag.
- binutils 2.47: `objcopy`, `strip` (built as `strip-new`), `size`, `ar`, `c++filt` (built as `cxxfilt`), `elfedit`.
- elfutils 0.197: `eu-strip`, `eu-elflint`, `eu-elfcmp`, `eu-size`, `eu-elfclassify`. `strip.c` uses glibc's
  `FNM_EXTMATCH`; it is defined as 0 (plain `fnmatch()` patterns for `--remove-section`/`--keep-section`). eu-strip
  uses elfutils' own `crc32()` while libdw pulls zlib's `crc32.o` for inflate; both are the same CRC-32, and the
  static link of that one program gets `-Wl,--allow-multiple-definition`. The `libelf.a` for dependants is unchanged
  in content, but the recipe hash changes, so bpftool, bcc, bpftrace and ltrace are rebuilt.
- sqlite 3.55.0: `sqldiff` and `sqlite3_rsync`. Their sources (`tool/sqldiff.c`, `tool/sqlite3_rsync.c`) are not in
  the autoconf tarball; `sqlite-src-3550000.zip` of the same release is an extra source (SHA3-256
  `1f452f4ec87773effe57e6cb21a437383b90837d4ad68873de3cecca3c193f0f` on sqlite.org/download.html, verified at pin
  time). Compiled as `main.mk` does: the tool source with the amalgamation (`RSYNC_OPT` for sqlite3_rsync). The
  zip's `LICENSE.md` (public-domain dedication) is shipped as the licence text; the autoconf tarball has none.
- sysstat 12.8.1: `sar` and its collector `sadc`. sar starts `SADC_PATH` = `sa_lib_dir/sadc`; `sa_lib_dir` is now
  `/system/etc/android-linux-tools/libexec`, and `sadc` is a libexec-only row.
- squashfs-tools 4.7.5: `sqfstar`, `sqfscat` (upstream installs them as links to mksquashfs/unsquashfs; mode
  by `argv[0]`; hardlinks made at install). socat 1.8.1.3: `procan`, `filan`.

### bcc libbpf-tools 0.37.0 (57 tools; static)
| Source | Observed |
|---|---|
| upstream `libbpf-tools/Makefile` | builds libbpf from `../src/cc/libbpf`, a bootstrap bpftool from the `bpftool` submodule, BPF objects with `clang -target bpf` against `$(ARCH)/vmlinux.h`, skeletons with `bpftool gen skeleton`, and links each tool with `-lelf -lz`; `ARCH`, `CC`, `CLANG`, `BPFTOOL`, `EXTRA_CFLAGS`, `EXTRA_LDFLAGS` are overridable; blazesym (Rust) only for x86 |
| AOSP external/bcc | has `libbpf-tools/` with an `Android.bp` |
| buildroot package/bcc, aports community/bcc | 0.37.0, the Python/LLVM bcc (not the libbpf-tools) |
| Termux | absent |

Chosen approach: a recipe of its own (`libbpf-tools.sh`) on the bcc tarball that the bcc recipe pins, so the bcc
recipe (symbol helpers for bpftrace) stays as it is. Upstream's Makefile with `ARCH=arm64`, `CC` = the NDK clang,
`CLANG=clang` (the NDK clang, `-target bpf`), `USE_BLAZESYM=0`:
- libbpf: the tree has no libbpf recipe (bpftool and bpftrace bundle theirs); the tools are built against the
  libbpf in the bcc tarball (`src/cc/libbpf`), which is the version they are written for. libelf from the elfutils
  recipe, zlib from the NDK.
- Bootstrap bpftool: the tarball's `libbpf-tools/bpftool` submodule has no libbpf of its own (nested submodule), so
  the native `bootstrap/bpftool` is built from the bpftool 7.8.1 source release that the bpftool recipe pins, with
  the builder's gcc, libelf and zlib (`SKIP_CRYPTO=1`). It only runs `gen skeleton`.
- BPF objects: `BPFCFLAGS` gets `-idirafter` for the NDK sysroot's kernel UAPI headers (javagc's `usdt.bpf.h` includes
  `<linux/errno.h>`, and the builder has no arm64 `<asm/...>`) and `-ffile-prefix-map`.
- argp: bionic has none; argp-standalone 1.5.0 as in the elfutils recipe. `-Wno-error`: upstream compiles with
  `-Werror`. mountsnoop.c defines a stub `strerrorname_np()` for non-glibc systems; bionic has the function (API
  35), so the stub is disabled for bionic (sed).
- All 57 programs of upstream's `APPS` list are installed; the recipe names them and fails if one does not build.
- Patch `libbpf-tools/0001-vdso-image-in-a-memfd-on-android.patch` (written for this module): the vDSO copy of the
  user-stack symbolizer (`trace_helpers.c`) is a `memfd_create()` file instead of a mkostemp() file in `/tmp`
  (capable, futexctn, memleak, offcputime and profile printed "failed to create temp file" for every `[vdso]`
  address and left it unnamed).
  The alias names (`ext4dist`, `xfsslower`, `killsnoop`, ...: links that select a mode by `argv[0]`) are not
  installed: `fsdist -t <fs>`, `fsslower -t <fs>` and `sigsnoop -k` do the same.

### lldb-server (LLVM 23.1.8; static)
| Source | Observed |
|---|---|
| aports main/lldb | 23.1.5, standalone lldb build against the installed LLVM (`LLDB_BUILT_STANDALONE=ON`, shared libLLVM) |
| Termux packages/libllvm | 21.1.8, lldb as part of the LLVM package with Python (`LLDB_ENABLE_PYTHON=ON`, `LLVM_LINK_LLVM_DYLIB=ON`) |
| AOSP external/lldb-utils | helper scripts only; the NDK ships a prebuilt static `lldb-server` |

Chosen approach: a recipe of its own (`lldb-server.sh`) on the LLVM tarball that the llvm recipe pins, with its own
build directories. The llvm recipe (BPF-only static libraries for bpftrace) is not changed, so bpftrace links the
same libraries as before. `LLVM_ENABLE_PROJECTS="clang;lldb"` (lldb requires clang), `LLVM_TARGETS_TO_BUILD=AArch64`,
Python, Lua, libedit, curses, lzma and libxml2 off; native `llvm-min-tblgen`, `llvm-tblgen`, `clang-tblgen` and `lldb-tblgen` first with
the builder's g++ (`LLVM_NATIVE_TOOL_DIR`); then only the `lldb-server` ninja target, linked static like the NDK's.

### libtirpc 1.3.8 and nfs-utils 3.2.1 (mount.nfs, mount.nfs4, umount.nfs, umount.nfs4; dynamic)
| Source | Observed |
|---|---|
| Termux root-packages/nfs-utils | 3.1.1 from SourceForge, full package (`--disable-gss`), depends on keyutils, libblkid, libcap, libdevmapper, libevent, libmount, libnl, libsqlite, libtirpc, libuuid, openldap |
| Termux packages/libtirpc | 1.3.8, `--disable-gssapi --enable-rpcdb` |
| buildroot package/nfs-utils | 3.1.1, `--enable-tirpc --disable-junction --disable-nfsdctl --without-tcp-wrappers`, host rpcgen, depends on libevent, libnl, libtirpc, sqlite, util-linux |
| OpenWrt net/nfs-kernel-server | 2.9.1, `--disable-caps --disable-gss --with-rpcgen=internal` |
| aports main/nfs-utils | 2.6.4, `--with-rpcgen=internal --enable-nfsv4` |
| AOSP | absent |

Chosen approach: nfs-utils 3.2.1 from kernel.org (`sha256sums.asc` by the kernel.org autosigner), only
`mount.nfs`: `--disable-nfsv4 --disable-nfsv41` (these switch off idmapd, nfsidmap and the NFSv4 server parts, not
NFSv4 mounting, which is the kernel's), `--disable-gss --disable-uuid --disable-nfsdcld --disable-nfsrahead
--disable-nfsdctl --disable-junction --disable-caps --disable-ldap --without-systemd --without-tcp-wrappers
--with-rpcgen=internal`; `make` in
`tools/rpcgen` (with the builder's gcc), `support/{include,misc,nfs,export}`, `support/reexport libreexport.a` and
`utils/mount mount.nfs`.
- The 3.2.1 tarball (as signed in `sha256sums.asc`) still carries `AC_INIT(..., [3.1.1])`, so `mount.nfs -V` prints
  "nfs-utils 3.1.1". That is upstream's version string, not a wrong download.
- configure requires libnl, libevent, `<uuid/uuid.h>`, `res_querydomain` in libresolv and `getrpcbynumber()` even
  for the mount helper: libnl and libevent recipes as dependencies, libuuid from the util-linux recipe, an empty
  `libresolv.a` with `ac_cv_lib_resolv___res_querydomain=yes`, and `ac_cv_func_getrpcbynumber=yes` (libtirpc has
  it; the check does not link libtirpc).
- Patch 0001: `support/nfs` (in `libnfs.la`, which mount.nfs links) uses `getservbyname_r()` and `getdtablesize()`,
  which bionic lacks. `-Dversionsort=alphasort` for the drop-in directory reader of conffile.c.
- libtirpc: `--disable-gssapi`; `NETCONFIG` is `/system/etc/android-linux-tools/etc/netconfig` and the file
  (libtirpc's `doc/netconfig`) is shipped there, because rpcbind queries (NFSv3) need the transport database and
  Android has no `/etc/netconfig`.
- The three other names are links to mount.nfs upstream (`install-exec-hook`); the program selects mount/umount
  by `argv[0]`, so each name needs a file of its own name: since v2.9-r13 hardlinks `customize.sh` makes at install
  (one copy per name before).
- Dynamic: the server name is resolved with `getaddrinfo()`.

### android-tools 37.0.1 (adb, fastboot, simg2img, img2simg, lpunpack, lpmake; dynamic)
| Source | Observed |
|---|---|
| nmeum/android-tools | CMake packaging of the AOSP platform-tools sources; the release tarball contains the vendored AOSP trees (already patched), BoringSSL, fmt and libusb; needs protobuf (with protoc), brotli, lz4, zstd, PCRE2 and `gtest/gtest_prod.h`; options `ANDROID_TOOLS_USE_BUNDLED_LIBUSB`, `ANDROID_TOOLS_USE_BUNDLED_FMT`, `ANDROID_TOOLS_ADB_ENABLE_MDNS` (Rust, default off) |
| Termux packages/android-tools | the same 37.0.1 tarball (same sha256), `-DANDROID_TOOLS_USE_BUNDLED_LIBUSB=ON`, system abseil/protobuf/fmt, about 30 patches: `#undef __ANDROID__` or `#if 0` around platform-only code (liblog, libbase properties, liblp, libziparchive), lowered `__INTRODUCED_IN` levels in the vendored `android/log.h`, and a termux-usb device path in the USB code |
| aports community/android-tools | 37.0.0_p1, system libusb, `-DANDROID_TOOLS_ADB_ENABLE_MDNS=ON` |
| buildroot package/android-tools | the 4.2.2 Debian source, not comparable |

Chosen approach: the release tarball, the six programs as ninja targets, bundled libusb (usbfs through
`/dev/bus/usb`; no udev), bundled fmt and BoringSSL, mDNS off (no Rust part).
- protobuf 3.21.12 (`protobuf.sh`): the last release line without the abseil dependency; a native `protoc` of the
  same version is built with the builder's g++ and passed as `Protobuf_PROTOC_EXECUTABLE`. On Android protobuf logs
  through liblog; the two `__ANDROID__` blocks in `stubs/common.cc` and the `log` link line are disabled so that no
  `liblog.so` dependency appears. brotli 1.2.1 and PCRE2 10.50 (`brotli.sh`, `pcre2.sh`), lz4 and zstd from the
  tree. googletest 1.18.0 is an extra source for the one header.
- The AOSP sources treat `__ANDROID__` as "part of the platform image". Three patches select the host code paths
  where the platform variant cannot work in a stand-alone tool: 0001 liblog (default logger stderr instead of
  logd/pmsg, and the vendored header's API-37 annotation on a function that the static liblog itself defines; from
  the Termux patches), 0002 libutils (`vndksupport/linker.h`) and liblp (`android_get_control_file`), 0003 adb
  `transport.cpp` (since 37.0.1 it includes the platform adbd's generated aconfig header `com_android_adbd_flags.h`,
  which is not in the tarball, under `__ANDROID__`; `&& !ADB_HOST` keeps the host adb, built with `ADB_HOST=1`, on
  the path of every other host build; the same change as Termux's `vendor_adb_transport.cpp.patch`).
  `-DINCFS_SUPPORT_DISABLED=1`: libziparchive's incremental-fs signal handling needs the platform's incfs library.
  The Termux USB patches (for termux-usb) are not used: libusb opens the usbfs nodes directly.
- Since 37.0.1 adb also links `vendor/libprocinfo`, which has no NOTICE or LICENSE file (Apache-2.0 headers
  only); Apache-2.0 is already in the licence field and its text is in `adb/NOTICE`.
- No `liblog.so`: the programs need `libc.so`, `libm.so`, `libdl.so` and `libz.so`. Dynamic because adb resolves
  host names (`adb connect`).
- adb's key pair is in `$HOME/.android`; root's home directory is `/`. When `HOME` is unset or not writable the
  wrapper sets `HOME=/data/local/android-linux-tools` (created 0700) for root and `HOME=/data/local/tmp` for other
  users. `/data/local` is `root root 0751` (AOSP `rootdir/init.rc`), so only root can create or replace entries
  there; `/data/local/tmp` is `shell shell 0771`. If root cannot create or write the directory, the wrapper
  stops with a message (in `/data/local/tmp` the shell user could read or replace root's key pair).

### git 2.56.1 (git, git-remote-http/https; dynamic)
| Source | Observed |
|---|---|
| Termux packages/git | 2.56.0, configure with `--with-curl --with-expat --with-shell=$PREFIX/bin/sh`, make `NO_NSEC=1 NO_GETTEXT=1 NO_INSTALL_HARDLINKS=1 USE_LIBPCRE2=1 CSPRNG_METHOD=openssl`, Rust enabled; patches include `run-command.c.patch` (no `pthread_setcancelstate` under `__ANDROID__`) |
| buildroot package/git | 2.54.0, configure, optional openssl, pcre2, libcurl, expat |
| aports main/git | 2.56.0 with subpackages for the Perl and daemon parts |
| OpenWrt net/git | 2.50.1, `--without-iconv`, the http helpers as a separate package |
| AOSP | absent |

Chosen approach: the plain Makefile (no configure) with `NO_GETTEXT NO_PERL NO_PYTHON NO_TCLTK NO_EXPAT NO_OPENSSL
NO_RUST NO_INSTALL_HARDLINKS`, `PTHREAD_LIBS=` (pthreads are in bionic's libc), `DEFAULT_PAGER=less`,
`DEFAULT_EDITOR=nano`, and libcurl from the curl recipe (which now also installs its library, headers and
`curl-config`): mbedTLS, CA file `$ALTDIR/etc/ssl/cert.pem`. SHA-1/SHA-256 are git's bundled implementations.
- Paths are compiled in under `/system/etc/android-linux-tools`: `gitexecdir` = `libexec` (where every ELF of the
  module must be: `git`, `git-remote-http`, `git-remote-https`, the last a hardlink of `git-remote-http` made at
  install), `template_dir` = `share/git-core/templates`,
  `sysconfdir` = `etc` (system configuration `etc/gitconfig`). Nothing refers to the module directory.
- Shell: `SHELL_PATH` is used both to run the build's own scripts and as the shell compiled into git. The build
  runs with the builder's `/bin/sh`; only the C string (`SHELL_PATH_CQ` in the Makefile) is `/system/bin/sh`.
- Script commands: `git submodule`, `mergetool`, `difftool--helper`, `merge-octopus`, `merge-one-file`,
  `merge-resolve`, `request-pull`, `filter-branch` and `quiltimport` are shell scripts. The module's libexec holds
  only ELF programs (`check.py`), and data files are installed non-executable, so the scripts are plain files in
  `share/git-core` (their `. git-sh-setup`-style includes rewritten to full paths), and
  `ndk/module/git/gitconfig` defines one alias per command that runs the script with the module's bash from the
  directory git was started in. git consults aliases only when it finds no built-in or external command of that
  name. `git-upload-pack`, `git-receive-pack` and `git-upload-archive` are wrappers (`git upload-pack ...`) for the
  remote side of ssh transfers.
- Patch 0001: bionic has no thread cancellation (`pthread_setcancelstate`); a no-op for run-command.c.
- Not built: Perl/Python/Tcl parts, `git-http-push` (expat), the ftp helper names, gettext. Built but not
  shipped: `git-imap-send`, `git-daemon`, `git-shell`.

### ripgrep 16.0.0 (rg) and fd 10.5.2 (dynamic)
| Source | Observed |
|---|---|
| Termux packages/ripgrep, packages/fd | the same versions from the GitHub tag archives, `cargo build --release` for the Android target; ripgrep with `--features pcre2` |
| aports community/ripgrep, community/fd | `cargo fetch --target $CTARGET --locked`, then `cargo auditable build --release --frozen` (ripgrep with `pcre2`; fd also with `use-jemalloc`) |
| buildroot, OpenWrt | ripgrep 14.1.1 / 15.1.0 through their cargo infrastructure |

Chosen approach: Rust 1.99.1 from the builder image (see the builder facts), target `aarch64-linux-android`,
linker `aarch64-linux-android35-clang` (`CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER`), `cargo build --release
--locked --offline`.
- How crates are fetched: `CARGO_HOME=.work/ndk/dl/cargo-home` (next to the other downloads, kept by `--clean`).
  `cargo fetch --locked --offline --target aarch64-linux-android` runs first; only if crates are missing it runs
  again without `--offline`, which downloads them from crates.io (the sparse index and static.crates.io) and
  checks each against the SHA-256 recorded in the package's `Cargo.lock`. The build itself runs with `--offline`,
  so a rebuild with that cache needs no network. `--locked` refuses any change to `Cargo.lock`. ripgrep fetches for
  `--target x86_64-unknown-linux-gnu` (the builder) as well: `cargo tree --offline` in `alt_crate_licenses` also
  resolves the host platform's dependencies, and ripgrep 16.0.0's `Cargo.lock` has an x86-only one (`core_detect`,
  for encoding_rs).
- `--remap-path-prefix` for the crate cache and the source directory (no build paths in the programs), build-id
  from the linker, stripping by `install_bin`. `CFLAGS`/`LDFLAGS` of `env.sh` are not passed to cargo (build scripts
  run on the builder).
- ripgrep: `--features pcre2` (since v2.9-r12, as Termux and aports build it) with `PCRE2_SYS_STATIC=1`: the
  pcre2-sys crate (0.2.10, Cargo.lock) compiles its bundled PCRE2 10.46 with the NDK clang
  (`CC_aarch64_linux_android`) instead of probing pkg-config, and its build.rs leaves JIT off for
  `aarch64-linux-android`. PCRE2's licence notice is only in the headers of its sources (the crate ships no PCRE2
  licence file), so `alt_crate_licenses` copies those of `upstream/src/pcre2_compile.c` and `pcre2_match.c`
  (University of Cambridge; between them every year range of the other compiled files) into
  `LICENSE.pcre2-source-notices` and stops when pcre2-sys is not in the cargo tree; LICENSE adds `BSD-3-Clause WITH
  PCRE2-exception` as for the pcre2 recipe and nmap's bundled copy.
- fd: `--no-default-features --features completions`: the default
  `use-jemalloc` builds the bundled jemalloc, which is not set up for bionic; the system allocator is used.
- Dynamic: Rust's standard library for this target links `libc.so` and `libdl.so`; all crates are static.
- Licences: the packages' own files plus, per linked crate (`cargo tree -e normal,build`), its licence files as
  `LICENSE.crate-<name>-<version>-<file>` and a list in `LICENSE.crates.txt`, and the notice of Rust's standard
  library with the MIT and Apache-2.0 texts from the builder's toolchain (`LICENSE.rust-std-*`).

### fzf 0.76.0 (static)
Sources: upstream `Makefile` (`go build -a -ldflags "-s -w -X main.version=... -X main.revision=..." -trimpath`);
Termux packages/fzf (0.75.0, `go build`); aports community/fzf (`go build -ldflags "-X main.version=... -X main.revision=..."`). Chosen approach: the pinned Go toolchain of the
eCapture recipe and the same link (cgo, external link by the NDK clang, `-static`, the `libpthread`/`liblog` stubs),
modules from `go.sum` in `.work/ndk/dl/go-mod` (offline when cached), upstream's version and revision strings
(`96b2a98`, the tag's commit). Licences of the linked modules and of Go are collected as for eCapture.
Patch `0001-temporary-files-in-ALT_FZF_TMPDIR.patch`: `--popup` runs a script from `$TMPDIR` by name, and in
`/data/local/tmp` the shell user could replace root's. The wrapper names the root-only
`/data/local/android-linux-tools/tmp` for root (it stops with a message if that directory cannot be used).

### ncdu 1.22 (static)
Sources: buildroot package/ncdu and OpenWrt utils/ncdu (1.22 from dev.yorhel.nl, ncurses); Termux packages/ncdu
(1.23.0 from another repository, `--with-shell`). Chosen approach: 1.22 from dev.yorhel.nl (signature of Yoran
Heling, `74460D32B80810EBA9AFA2E962394C698C2739FA`), the C line of ncdu (2.x is written in Zig),
`--with-ncursesw --with-shell=/system/bin/sh` with the ncurses recipe.

### picocom 2024-07 (static)
Sources: Termux packages/picocom, buildroot package/picocom and aports community/picocom all use 2024-07 from
gitlab.com/wsakernel/picocom (the maintained continuation; OpenWrt still has 3.1 of the original repository). The
source has an `Android.mk`. Chosen approach: the GitLab tag archive, upstream's Makefile with `CC` = the NDK clang
(linenoise, flock locking and custom baud rates as in the Makefile's defaults).

### rizin 0.9.1 (rizin, rz-bin, rz-asm, rz-hash, rz-diff, rz-find, rz-gg, rz-ax, rz-run, rz-sign, rz-ar; static)
| Source | Observed |
|---|---|
| upstream `BUILDING.md`, `.github/meson-android-aarch64.ini` | Android: meson cross file for the NDK, `--default-library static -Dblob=true -Dstatic_runtime=true`; the blob is one executable that selects the program by the basename of `argv[0]`, the other names are installed as links |
| Termux packages/rizin | 0.9.1 source release, shared build against system capstone, libzip, lz4, lzma, libmagic, openssl, tree-sitter, xxhash, zstd |
| aports (main, community), buildroot | absent |

Chosen approach: upstream's Android configuration with the subprojects bundled in the source release
(`--wrap-mode=nodownload`), a generated cross file with the flags of `env.sh`, prefix
`/system/etc/android-linux-tools` so that the data directory is `$ALTDIR/share/rizin` (shipped from the meson
install).
- A cross build compiles pcre2 and softfloat a second time for the builder; upstream's wraps clone them with git
  (`pcre2_cross_native` at the pcre2-10.47 commit, `softfloat_cross_native` at the revision of `softfloat`). The
  recipe copies the bundled `pcre2-10.47` and `softfloat` trees instead.
- Patch 0001: the module's commands are wrappers that exec one file, so `argv[0]` is always `rizin`. The blob gets
  `--blob-main=<program>`; the `rz-*` rows of `ndk/tools.tsv` pass it. One 52 MB program instead of eleven.
- Static like upstream's Android build; host names in `rizin` URIs (`gdb://host:port`, `http://`) therefore need
  numeric addresses.
- Licences: rizin's `LICENSES/` (REUSE) and `COPYING.LESSER`, and for every subproject meson configured
  (`alt-build/meson-info/intro-projectinfo.json`) its top-level `COPYING*`/`LICENSE*`/`LICENCE*`/`License*`/
  `NOTICE*` and `LICENSES/*` files as `LICENSE.subproject-<dir>-<file>`. Texts kept elsewhere: libmspack's
  `libmspack/COPYING.LIB` (LGPL-2.1; its sources say "LGPL version 2.1"), lz4's `lib/LICENSE` (BSD-2-Clause, the
  library rizin links; the top-level `LICENSE` only points to it), zydis' MIT block at the top of
  `amalgamated-dist/Zydis.c` (the in-tree copy has no licence file and no copyright line), plus the upstream
  `LICENSE` files of zydis 4.1.0 (GitHub archive of tag `v4.1.0`, commit `569320ad3c4856da13b9dbf1f0d9e20bda63870e`)
  and of the Zycore it bundles (zycore-c commit `74620eefd233bec20daeb66e78e744ff06e273b7`, the `dependencies/zycore`
  submodule at that tag), pinned by sha256 in `EXTRA_SRCS`. rzar, rzgdb, rzheap, rzqnx, rzwinkd (rizin's
  own code), rizin-shell-parser (`grammar.js`, `src/scanner.c`: SPDX LGPL-3.0-only; its `package.json` says ISC and
  its `Cargo.toml` MIT) and nettle (rizin's copy of GNU Nettle 3.7.3, every file SPDX LGPL-3.0-only) are covered by
  rizin's `LICENSES/` texts. Any other configured subproject without a licence text stops the build.

### Not ported
None since v2.1: every tool of v1 (and wg-quick, awg, awg-quick, drill, ethtool-ng, and the v2.4, v2.5 and v2.6 additions) is an NDK build. Since
v2.2-r2 there is no Alpine fallback: `ndk/scripts/stage.py` fails if a tool of `ndk/tools.tsv` has no NDK build,
and `ndk/scripts/check.py` fails on a `lib/` directory, the resolv.conf overlay, or ELF files outside
`$ALTDIR/libexec/`.

## Additions after v2.6-r5

Sources surveyed on 2026-11-17: AOSP `platform/external/*` (main), Termux packages (commit
`a5fd2b5dc5673ab1c61a05030661834938f73bf1`), Alpine aports (master), buildroot (master), OpenWrt packages (master).

### exfatprogs 1.4.5 (mkfs.exfat, fsck.exfat, tune.exfat, exfatlabel, dump.exfat; static)
| Source | Observed |
|---|---|
| AOSP external/exfatprogs | 1.2.1 (METADATA, upgraded 2023-09-13), Soong `Android.bp`; `mkfs.exfat` links `libext2_blkid` (e2fsprogs' blkid), for which `mkfs/mkfs.c` has a code path without util-linux |
| Termux packages/exfatprogs | 1.4.4 from the GitHub tag archive, `autoreconf -fi`, depends on libblkid, no patches |
| aports community/exfatprogs | 1.4.4, `util-linux-dev` (libblkid) and `musl-fts-dev`, plain `./configure`, no patches |
| buildroot package/exfatprogs, OpenWrt utils/exfatprogs | 1.2.9 and 1.4.3 from the release tarball; OpenWrt depends on libblkid |

Chosen approach: the release tarball (`configure` included, no autoreconf), `configure_std`, then `make` with
`LDFLAGS=$LT_LDFLAGS` (libtool drops a plain `-static` from program links; `-all-static` keeps them static). No
patches. CHECKSUM_SOURCE: `.asc`, Hyunchul Lee key `D58529CC5376E36D6E1E6F6234F230FAF78E48D3` (current key from
keys.openpgp.org; the keyserver.ubuntu.com copy carries an older expiry date), and the release's `.sha256`.

Why:
- `configure` requires a libblkid (`PKG_CHECK_MODULES([BLKID], [blkid >= 2.20])`, else e2fsprogs' blkid).
  mkfs.exfat uses it to report an existing filesystem or partition table before formatting. The util-linux recipe
  already builds libblkid for `blkid-ng`; it now also installs `libblkid.a`, `blkid.h` and `blkid.pc` into its
  package, as it does for libuuid, and exfatprogs depends on util-linux. The util-linux programs are unchanged.
- `exfat2img` and `lsdosattr`/`chdosattr` are built by upstream's Makefile but not shipped.

### dosfstools 4.2 (mkfs.fat, fsck.fat, fatlabel; static)
| Source | Observed |
|---|---|
| AOSP external/dosfstools | present (a Makefile tree with `src/`, `debian/` and NOTICE; no METADATA file); Android's own FAT tools are `fsck_msdos`/`newfs_msdos` (external/fsck_msdos, external/newfs_msdos) |
| Termux packages/dosfstools | 4.2 release tarball, `--enable-compat-symlinks`, depends on libiconv |
| aports main/dosfstools | 4.2, `./configure`, no patches |
| buildroot package/dosfstools | 4.2, `--enable-compat-symlinks`, `LIBS=-liconv` with libiconv when the C library has no iconv |
| OpenWrt utils/dosfstools | 4.2 release tarball, iconv dependency |

Chosen approach: `configure_std --without-iconv`, then `make`. No patches. `mkfs.vfat`, `mkfs.msdos` and
`fsck.vfat` are wrappers for the same programs (upstream's `--enable-compat-symlinks` names), so no symlinks are
installed. CHECKSUM_SOURCE: `.sig`, Andreas Bombe key `25714AECDBFDACEE1CE95FE77F6022516E869F64`.

Why:
- bionic's `iconv_open` knows only ASCII and the Unicode encodings, not `CP850`, so iconv conversions of FAT names
  would fail; without iconv dosfstools uses its built-in CP850 table (`src/charconv.c`).
- Termux and buildroot pull in GNU libiconv for the other codepages; that dependency was not added.

### Info-ZIP Zip 3.0 and UnZip 6.0 (zip, zipcloak, zipnote, zipsplit, unzip, funzip, zipinfo; static)
| Source | Observed |
|---|---|
| AOSP | no external/zip or external/unzip (404); Android's own `unzip`/`zipinfo` are symlinks to ziptool (system/libziparchive `Android.bp`) |
| Debian zip 3.0-16, unzip 6.0-31 | `debian/patches/series`: zip 17 patches (typos, build hardening, gcc 14 configure fix, CVE-2018-13410, a Unicode file name overflow, command injection, symlink update detection); unzip 34 patches (CVE-2014-8139/8140/8141/9636/9913, CVE-2015-7696/7697, CVE-2016-9844, CVE-2018-1000035, CVE-2018-18384, CVE-2019-13232 (zip bombs), CVE-2022-0529/0530, CAN-2026-2034440/2034442/2034443, uid/gid, timestamps, Zip64 from Windows). unzip `debian/rules`: `make -f unix/Makefile unzips` with `-DACORN_FTYPE_NFS -DWILD_STOP_AT_DIR -DLARGE_FILE_SUPPORT -DUNICODE_SUPPORT -DUNICODE_WCHAR -DUTF8_MAYBE_NATIVE -DNO_LCHMOD -DDATE_FORMAT=DF_YMD -DUSE_BZIP2 -DIZ_HAVE_UXUIDGID -DNOMEMCPY -DNO_WORKING_ISPRINT`; zip: `unix/configure` then `make -f unix/Makefile generic` |
| Termux packages/zip, packages/unzip | the same tarballs; unzip with Debian's defines and 24 CVE/bugfix patches, a patch that drops `unix/configure`'s run tests, and `unzip.c.patch` (always treats the native charset as UTF-8); zip with a patch that answers the UID/GID run test |
| aports main/zip, main/unzip | zip 3.0-r13 (6 patches), unzip 6.0-r16 (its own CVE series, including CVE-2021-4217) |
| buildroot package/zip, package/unzip | zip: `-I. -DUNIX -DUIDGID_NOT_16BIT`; unzip from Debian's `unzip_6.0.orig.tar.gz` built with CMake, `-DLARGE_FILE_SUPPORT` |
| OpenWrt packages utils/unzip | 6.0 from SourceForge |

Chosen approach: the SourceForge tarballs `zip30.tar.gz` and `unzip60.tar.gz` (Info-ZIP publishes no signature; their
sha256 equals the `.orig.tar.gz` of Debian's `.dsc`, signed by Santiago Vila, key
`D54C3BFAFFB042DE382DA5D741CE7F0B9F1B8B32`) and Debian's `zip_3.0-16.debian.tar.xz` / `unzip_6.0-31.debian.tar.xz` as
`EXTRA_SRCS` from snapshot.debian.org (sha256 also from those `.dsc` files). `build()` applies the series in order.
- unzip: every patch except `this-is-debian-unzip.patch` (it only changes the usage banner to "UnZip ... by Debian").
  Built as `debian/rules` does with the same defines without `USE_BZIP2`; `unzip` and `funzip` are shipped, `zipinfo`
  is a wrapper for `unzip -Z`. `unzipsfx` is built by the `unzips` target but not shipped.
- zip: the whole series. `unix/configure` as `debian/rules` runs it; with the series' configure fix it finds the
  NDK headers and functions (the generated `flags` are checked for `-DUNICODE_SUPPORT` and the absence of
  `-DNO_DIR`, `-DZMEM`, `-DNO_ERRNO`, `-DNO_MKSTEMP`). Its Large File Support test executes a test program, which a
  cross build cannot run, so `-DLARGE_FILE_SUPPORT` is passed (Zip64; `off_t` is 64-bit on aarch64).
- Licence: `LICENSE` (Info-ZIP) of each tarball plus Debian's `debian/copyright` as `LICENSE.debian-copyright`.

Why:
- Info-ZIP has made no release since 2009; Debian's series is the maintained set of fixes, and the `.dsc` signature
  covers both the upstream tarball and the patches.
- No UTF-8 patch (Termux's `unzip.c.patch`): bionic's locale is UTF-8 by default and `setlocale(LC_CTYPE, "")`
  selects UTF-8 whatever `LANG` says (bionic `libc/bionic/locale.cpp`: `__bionic_current_locale_is_utf8 = true`,
  `__is_utf8_locale("")` is true), and `nl_langinfo(CODESET)` is then `"UTF-8"` (`libc/bionic/langinfo.cpp`), so
  unzip's own codeset test already selects native UTF-8.
- No bzip2 library is in this tree; Zip and UnZip handle stored and deflated entries (the methods Zip writes).

### 7-Zip 26.07 (7zz; static)
| Source | Observed |
|---|---|
| AOSP | absent (external/7zip 404) |
| upstream `DOC/readme.txt`, `CPP/7zip/cmpl_clang_arm64.mak` | Linux build with `make -C CPP/7zip/Bundles/Alone2 -f ../../cmpl_clang_arm64.mak` (7zz, arm64 assembler with `USE_ASM=1`); `DISABLE_RAR=1` / `DISABLE_RAR_COMPRESS=1` leave out the RAR code |
| Termux packages/7zip | 26.06 source from the GitHub release, `cmpl_clang_arm64.mak` with `-D_GNU_SOURCE` added to CC/CXX, `-Werror` removed with sed; builds 7z, 7za, 7zr, 7zz and the 7z.so plugin; patches for the Termux temp path, plugin path and `timespec_get` at API 29+ |
| aports main/7zip | 26.06, `cmpl_gcc.mak`, `DISABLE_RAR=1` ("RAR codec is non-free"), licence `LGPL-2.0-only` |
| Arch 7zip | 26.06 with RAR, licence `LGPL-2.1-or-later AND LicenseRef-UnRAR AND BSD-3-Clause AND BSD-2-Clause` |
| buildroot package/7zip, OpenWrt packages utils/7zip | absent (404) |

Chosen approach: `7z2607-src.tar.xz`, the asset of the GitHub release (github.com/ip7z/7zip) that
7-zip.org/download.html links; its sha256 equals the release asset digest (no signature upstream). The archive has no
top-level directory, so the recipe stores it under the name `7z2607-src.txz` (build.sh copies files of unknown type
into `$SRCDIR`) and unpacks it in `build()`. `make -C CPP/7zip/Bundles/Alone2 -f ../../cmpl_clang_arm64.mak` with
the NDK clang and the flags of `env.sh` added to `CC`/`CXX` (plus `-D_GNU_SOURCE`, as Termux and aports), upstream's
`-Werror` replaced by `CFLAGS_WARN_WALL="-Wall -Wextra"` on the make command line, link flags of `env.sh` through
`LDFLAGS_STATIC_3` (static), `LIB2=-ldl`. Only `7zz` (all formats built in, no plugin) is shipped. No patches.
Licences: `DOC/License.txt`, `DOC/copying.txt` (LGPL-2.1) and `DOC/unRarLicense.txt`.

Why:
- `7zz` needs no `7z.so` plugin, so no plugin path patch (Termux's `7z` loads `7z.so` from its prefix).
- RAR extraction is kept, as upstream's default build, Termux and Arch do. The unRAR licence lets the sources be
  used free of charge in software that handles RAR archives, but not to re-create the RAR compression algorithm,
  and forbids charging a fee for distributing unRAR. It is recorded in the licence expression
  (`LicenseRef-unRAR`). aports leaves it out with `DISABLE_RAR=1`.
- The `timespec_get` patch of Termux is not needed: without it 7-Zip uses `clock_gettime(CLOCK_REALTIME)`
  (`CPP/Windows/TimeUtils.cpp`).
- `MyGetTempPath()` (`CPP/Windows/FileDir.cpp`) returns `/tmp/` if it exists, else `./`; it is used for `-w`
  without a path. Termux patches it to its prefix; here it is unchanged (Android has no `/tmp`).

### mosh 1.4.0 (mosh-server, mosh-client; static)
| Source | Observed |
|---|---|
| AOSP | absent (external/mosh 404) |
| Termux packages/mosh | 1.4.0 release tarball with protobuf, ncurses, OpenSSL; a patch for the motd paths under its prefix; the Perl `mosh` front end is renamed `mosh.pl` (subpackage `mosh-perl`) and replaced by `mosh.cc`, a C++ front end written for Termux |
| aports main/mosh | 1.4.0 from the GitHub tag archive, `--enable-compile-warnings=error --enable-examples`; the front end in a subpackage that depends on Perl |
| buildroot package/mosh | 1.4.0 with zlib, ncurses, protobuf, `--with-crypto-library=openssl` (or nettle) |
| OpenWrt packages net/mosh | 1.4.0, `--disable-compile-warnings --disable-hardening --without-utempter` |

Chosen approach: `configure_std --with-crypto-library=openssl-with-openssl-ocb --without-utempter --disable-hardening`
with `PROTOC` = the native protoc of the protobuf recipe (`$DEPROOT/hostbin/protoc`), `protobuf_CFLAGS`/`protobuf_LIBS`
given directly (the protobuf recipe's `protobuf.pc` has absolute `/usr` paths, which build.sh's `prefix=` rewrite does
not cover), `-static-libstdc++`. Static. No patches.

Why:
- Static: mosh-client and mosh-server call `getaddrinfo()` only with `AI_NUMERICHOST | AI_NUMERICSERV` and
  `getnameinfo()` only with `NI_NUMERICHOST | NI_NUMERICSERV` (`src/network/network.cc`), so they never need the
  netd resolver (the other new static programs reference none of the resolver functions, `llvm-nm`).
- AES-OCB from OpenSSL 3's EVP interface instead of mosh's internal OCB with the deprecated `AES_encrypt` API.
- `--disable-hardening`, as OpenWrt: mosh's configure would add its own hardening flags (`-fPIE -pie`,
  `-fstack-protector-all`, ...) to a static link; `env.sh` already sets `-fstack-protector-strong
  -D_FORTIFY_SOURCE=2`.
- Locale: mosh-server refuses to start unless `nl_langinfo(CODESET)` is UTF-8 after `setlocale(LC_ALL, "")`
  (`src/util/locale_utils.cc`); on bionic that is always the case (see Info-ZIP above), so no wrapper variable or
  patch is needed.
- The `mosh` front end (`scripts/mosh.pl`) is Perl: it runs `ssh` to start `mosh-server new`, parses the
  `MOSH CONNECT` line and starts `mosh-client` with `MOSH_KEY`. It is not shipped and not replaced: the module has
  no Perl, and its wrappers can only start programs in `$ALTDIR/libexec` (stage.py, check.py), so a shell front end
  would need new machinery there. Usage without it is in the README.

### Vim 9.2.1646 (vim, vimdiff, view, rvim, rview; dynamic)
| Source | Observed |
|---|---|
| AOSP | absent (external/vim 404) |
| Termux packages/vim | 9.2.1350 from the GitHub tag archive (Vim tags every patch; Termux moves every 50 patches); cross answers `vim_cv_getcwd_broken=no vim_cv_memmove_handles_overlap=yes vim_cv_stat_ignores_slash=no vim_cv_terminfo=yes vim_cv_tgetent=zero vim_cv_toupper_broken=no vim_cv_tty_group=world ac_cv_small_wchar_t=no`, `--with-features=huge --enable-gui=no --without-x --with-tlib=ncursesw`, dynamic Perl/Python/Lua/Ruby/Tcl interfaces, libsodium; patches for its prefix (`'directory'` default, paths) |
| aports main/vim | 9.2.1352 from the GitHub tag archive, `./configure` per flavour (vim, gvim) |
| buildroot package/vim | 9.2.0943 from the GitHub tag, cross answers like Termux's (plus `vim_cv_tty_mode=0620`) |
| OpenWrt packages utils/vim | 9.2.1014 from git, three builds (`--with-features=tiny`, `normal`, `huge`) |

Chosen approach: the GitHub tag archive `v9.2.1646`, `configure_std --datadir=/system/etc/android-linux-tools/share
--with-features=huge --enable-gui=no --without-x --disable-netbeans --with-tlib=ncursesw --disable-libsodium
--disable-canberra --enable-fail-if-missing --with-compiledby=android-linux-tools`, Termux's cross answers and
`vim_cv_uname_output=Linux vim_cv_uname_r_output= vim_cv_uname_m_output=aarch64`. Make variables `VIMRTDIR=` and
`VIMRUNTIMEDIR=$ALTDIR/share/vim`, so `$VIM` and `$VIMRUNTIME` are both `$ALTDIR/share/vim`. Runtime files from
upstream's `make installruntime` (DESTDIR), copied to `$ALTDIR/share/vim` (no symlinks). One patch (below).
- `src/auto/pathdef.c` records the compile and link command lines for `:version`; they contain build paths. The
  recipe generates it first and replaces those two strings with a short description, then builds.
- Build date: `configure` takes `SOURCE_DATE_EPOCH` (exported by build.sh) as `BUILD_DATE`.
- `_FORTIFY_SOURCE`: Vim's configure lowers `-D_FORTIFY_SOURCE=2` of `env.sh` to `=1` (its comment: level 2
  "crashes Vim on strcpy(buf, "000") when buf is declared as char x[1] but actually longer"); every compile line
  of the build log has `=1`.
- Licences: `LICENSE` (Vim licence) and `runtime/doc/uganda.txt` as `LICENSE.uganda.txt`; the bundled code linked in
  the huge feature set: `src/xdiff/COPYING` (LGPL-2.1) and `src/libvterm/LICENSE` (MIT); the header blocks of
  `src/fuzzy.c`, `src/regexp_bt.c` and `src/xdiff/xhistogram.c` (BSD-3-Clause, Spencer-86) in
  `LICENSE.source-notices`.

Why:
- Dynamic: `channel_open()` (`src/channel.c`, behind `ch_open()`) resolves host names with `getaddrinfo()`, which
  needs netd (see "Static vs dynamic linkage").
- No interpreters (the module has no Perl, Python, Lua, Ruby or Tcl), no libsodium (Blowfish2 encryption stays
  available), no `xxd`.
- Termux's `'directory'` patch (swap files in its prefix's tmp) was not taken: Vim's default
  `.,~/tmp,/var/tmp,/tmp` keeps swap files next to the edited file when that directory is writable.
- System vimrc `ndk/module/vim/vimrc` (copied by the recipe to `$VIM/vimrc`): when the edited file's directory is
  not writable (adb shell starts in `/`), none of `~/tmp`, `/var/tmp`, `/tmp` exists on Android and the first
  change of a buffer gives E303 (`src/memline.c` `ml_open_file()`, called from `src/change.c` `changed()`).
  The vimrc appends `$ALT_VIM_SWAPDIR//` to `'directory'`; the vim wrappers set it to the caller's `TMPDIR`, and
  for root to the root-only `/data/local/android-linux-tools/tmp` (never `/data/local/tmp`; unset if that
  directory fails the checks). A system vimrc does not stop `defaults.vim` from loading (`src/main.c`: it is
  sourced when no user vimrc is found). viminfo needs nothing: with no `~/.viminfo` and no way to create one,
  `write_viminfo()` gives up without a message (`src/viminfo.c`).
- Patch `0001-temporary-directory-ALT_VIM_TMPDIR.patch`: vim makes one temporary directory in `$TMPDIR` and uses it
  by name for every shell command; in `/data/local/tmp` the shell user could swap root's. The wrappers name the
  root-only `/data/local/android-linux-tools/tmp` for root, when it can be used.

### zsh 5.9.3 (static)
| Source | Observed |
|---|---|
| AOSP | absent (external/zsh 404) |
| Termux packages/zsh | 5.9.2 from zsh.org; non-dynamic build with extra modules set to `link=static` in `config.modules` ("dynamic loading doesn't work on Android"); `--enable-function-subdirs`, fndir/scriptdir in its prefix, `--enable-site-fndir=no`, cross answers `zsh_cv_printf_has_lld=yes zsh_cv_rlim_t_is_longer=no zsh_cv_type_rlim_t_is_unsigned=yes`, the 64-bit type forced to `long long`; patches: `tmp_path.patch` (DEFAULT_TMPPREFIX), `Src-exec.c.patch` (`/bin/sh`), `disable-fdsan.patch`, a glob change, setresuid/setresgid stubs, TIOCSETD, module and completion paths |
| aports main/zsh | 5.9.2 from SourceForge, three patches (newuser text, tests) |
| Arch zsh | `--enable-function-subdirs --with-term-lib=ncursesw --with-tcsetpgrp --enable-pcre --enable-gdbm --enable-cap`, fndir under `/usr/share/zsh` |
| buildroot package/zsh | 5.9 release tarball, gdbm, cap and pcre per configuration |
| OpenWrt packages utils/zsh | 5.9.2 from SourceForge, dynamic modules (cross answers for the dynamic-loading tests) |

Chosen approach: `zsh-5.9.3.tar.xz` from zsh.org (`.asc`, Oliver Kiddle's key
`9F4EC7A0A204BF615341F1560EE22DA76A334BEAC2C2BBF3E883D5EC4E9C91F4`, whose only published copy is
`zsh.org/pub/zsh-keyring.asc`; the sha256 also equals zsh.org's `SHA256SUM` and the SourceForge release file, and the
tarball's files equal `git archive` of the tag `zsh-5.9.3` apart from generated ones).
`configure_std --disable-dynamic --enable-multibyte --with-term-lib=ncursesw --disable-gdbm --disable-pcre
--disable-cap --enable-function-subdirs --enable-site-fndir=no --enable-fndir=$ALTDIR/share/zsh/functions
--enable-scriptdir=$ALTDIR/share/zsh/scripts` with answers for configure's run tests (the recipe checks `config.h`
for the 64-bit type and FIFOs). In `config.modules` every module with `link=no` becomes `link=static` except
`zsh/net/tcp`, `zsh/zftp`, `zsh/newuser`, `zsh/example` and the three disabled above; 32 modules are linked in.
The function library from `make install.fns`.
- Patch 0001: `TMPPREFIX` starts as `$TMPDIR/zsh` on Android (fallback `/data/local/tmp/zsh`), after Termux's
  `tmp_path.patch`; here-documents, here-strings, `=(...)` and `fc` write temporary files there
  (`gettempfile()`/`gettempname()` in `Src/exec.c`, `Src/builtin.c`). For root the wrapper puts the root-only
  `/data/local/android-linux-tools/tmp` in `ALT_ZSH_TMPDIR`, which comes first (see bash, patch 0001).
  Limit: after `UID=` in root's zsh here-documents, `=(...)` and `fc` use `/data/local/tmp` again, but `$TMPPREFIX`
  still names the root-only directory, so a function that uses it (`calendar`) fails there.
- Patch 0002: a command without `#!` that `execve()` rejects is run with `/system/bin/sh` (Termux
  `Src-exec.c.patch`).
- Patch 0003: fdsan off at startup (Termux `disable-fdsan.patch`; here a direct call, the program is static).

Why:
- Static, as Termux: no dynamic module loading. Without `zsh/net/tcp` and `zsh/zftp` nothing resolves host names,
  so no netd dependency.
- Run-test answers for aarch64 bionic: `long` is 64-bit (`zsh_cv_long_is_64_bit=yes`; the cross default `no` would
  leave zsh with 32-bit integers), named FIFOs, `link()`, `lseek()`, `realpath(p, NULL)`, `/proc/self/fd` (process
  substitution), `/dev/ptmx` (zpty), ncurses' `tgetent` (accepts NULL, returns 1), rlim_t as Termux.
- Termux's glob, setresuid/setresgid, TIOCSETD and module-path patches were not taken: fdsan is off (the glob
  change works around descriptors closed behind a DIR*), setresuid/setresgid exist in bionic and are only reached
  for setuid use, `NTTYDISC` is not defined on Linux, and nothing is loaded dynamically.
- Licences: `LICENCE` (MIT-Modern-Variant); three completion functions are GPL (`_qdbus`, `_zypper`, `_osc`
  "GPLv2"). `_darcs` (GPL-2.0-or-later) is in the git tag but not in the 5.9.3 tarball, which was made with
  `tar --exclude-vcs` (it drops every entry named `_darcs`). zsh has no GPL text, so the GPL-2.0 text of SPDX license-list-data v3.29.0 (commit
  `31ba1a50e5397e00a304dbadc76531740e89ee48`, as cacert's MPL-2.0) is fetched by sha256 and shipped as
  `LICENSE.GPL-2.0.txt`. `LICENSE.source-notices`: the header notices of the linked files with other copyright holders
  (zsh-style terms, the BSD code in `Src/compat.c`, which bionic builds compile out while the file is linked, and
  Henry Spencer's Spencer-86 notice in the linked `Src/pattern.c`), collected at build time; a listed file without a
  notice stops the build. `Src/openssh_bsd_setres_id.c` compiles to an empty object and is not listed.

### tealdeer 1.9.1 (tldr; dynamic) and the tldr-pages
| Source | Observed |
|---|---|
| AOSP | absent |
| Termux packages/tealdeer | 1.9.1 from the GitHub tag archive, `cargo build --release` with the default features, no patches; no pages shipped (`tldr --update` downloads them) |
| aports testing/tealdeer | 1.9.0, `cargo auditable build --frozen --release --no-default-features --features native-tls` |
| tealdeer `Cargo.toml`, `src/config.rs`, `src/cache.rs` | default features `rustls-with-webpki-roots` and `rustls-with-native-roots` (ureq 3 with rustls/ring; native roots through rustls-platform-verifier); the default TLS backend is the first one compiled in; cache dir `$XDG_CACHE_HOME/tealdeer` or `$HOME/.cache/tealdeer` (etcetera's XDG strategy), `TEALDEER_CACHE_DIR` deprecated (a warning on every run), the config file's `cache_dir`; pages in `<cache>/tldr-pages/pages.<lang>/<platform>/<page>.md`; downloads from `https://github.com/tldr-pages/tldr/releases/latest/download/tldr-pages.<lang>.zip` |
| tldr-pages releases | the newest release is v2.3 (2025-03-07), but its assets (`tldr-pages.zip`, `tldr.sha256sums`, ...) carry an `updated_at` of the survey day: they are replaced with current pages, so their sha256 cannot be pinned |

Chosen approach: the tag archive (tag `v1.9.1`, commit `993a8e0232ef42c4d9935ff5598796b6e98bf213`, GitHub-verified
signature), Rust and cargo as for ripgrep/fd (`--locked --offline`, crate cache in `.work/ndk/dl/cargo-home`),
`--no-default-features --features rustls-with-webpki-roots`. The pages: the GitHub archive of tldr-pages commit
`1d22cad212727e60367d34448220134af98e82b5` (GitHub-verified signature) as `EXTRA_SRCS`, pinned by sha256; its
`pages/` directory (all platforms, English, as in the official `tldr-pages.en.zip`) is installed as
`$ALTDIR/share/tldr/pages.en`, its `LICENSE.md` (CC-BY-4.0) as `LICENSE.tldr-pages.md`.
- Patch 0001: when the user cache has no `pages.*` directory, page lookups and `--list` use
  `/system/etc/android-linux-tools/share/tldr`; no cache-age warning for those pages. `--update`, auto-update and
  `--clear-cache` only touch the user cache.
- Wrapper (`ndk/scripts/stage.py`): `XDG_CACHE_HOME` for a writable user cache when `HOME` is not writable (see
  README); it does not use `TEALDEER_CACHE_DIR` because of the deprecation warning.
- Licences: tealdeer's MIT and Apache-2.0 texts, every linked crate's licence files (`cargo tree`), Rust's
  standard library notice, the tldr-pages licence.

Why:
- `rustls-with-native-roots` uses rustls-platform-verifier, which on Android needs a JVM context from an app;
  a command-line program has none. WebPKI roots (the webpki-roots crate, Mozilla's list) need nothing at run time.
- Dynamic: `--update` resolves `github.com` with `getaddrinfo()`; Rust's std for this target links `libc.so` and
  `libdl.so` anyway.
- A pinned commit archive instead of the release asset: the asset is replaced.
- The pages are read-only in `/system`, so the shipped copy cannot be the user cache (`--update` deletes and
  re-creates the cache directory); the patch makes the read path fall back to it instead.

## v2.8 additions

Sources surveyed on 2026-11-24: AOSP `platform/external/*` (main), Termux packages (master
`124d0edd09260ff52cc2db6a37584f5e2967039b`: none of the v2.8 tools is packaged), Alpine aports (master
`b85d581c74aeee0a1a470413062456ad332c599a`), Arch Linux packaging (main), Debian (sid, salsa kernel-team/linux
`debian/latest` `f54d42aa5429949d6190ccb4072497a3439a41b6`), OpenWrt (openwrt
`71d45d777ba25f0d783290559aa7188c2c9e7ccc`,
packages `a831d8d08229e2ab2258c9c8a5eee196c98e6423`), buildroot (master `a5f3c5d1a42bec0df855753e6c85848d8fdf5746`),
nixpkgs (master `8f5eabb1c04c0061baed9e4818886072fcd5e0f9`) and the upstream sources.

### libtraceevent 1.9.1 (library for perf, trace-cmd and libtracefs)
| Source | Observed |
|---|---|
| AOSP external/libtraceevent | METADATA `libtraceevent-1.8.4`; Soong `cc_library` of `src/*.c` (`-D_GNU_SOURCE`), no plugins, no `PLUGIN_DIR` |
| Alpine main/libtraceevent | 1.9.1, meson `--default-library=shared`, plugins in a subpackage, no patches |
| Arch libtraceevent | 1.9.1, `make EXTRA_CFLAGS=... libdir_relative=lib prefix=/usr`, one documentation patch |
| Debian libtraceevent | 1:1.9.0-2 (sid), plain make with `libdir_relative=lib/<multiarch>` |
| OpenWrt package/libs/libtraceevent | 1.9.0, meson `-Ddoc=false`, ships four plugins |
| buildroot package/libtraceevent | 1.9.1, meson; `depends on !BR2_STATIC_LIBS # dlfcn.h`; a patch that turns BTF support off with kernel headers older than 6.0 |
| nixpkgs libtraceevent | 1.9.1, meson, no patches |
| upstream `Makefile`, `src/event-plugin.c` | `make libtraceevent.a`; `libdir_relative` defaults to `lib64` on LP64; plugins are shared objects loaded with `dlopen()` from `PLUGIN_DIR`, `$TRACEEVENT_PLUGIN_DIR` and `$HOME/.local/lib/traceevent/plugins` |

Chosen approach: the git.kernel.org snapshot of the signed tag `libtraceevent-1.9.1` (tag object
`888c0e1e01f3e1d0c11802c972299fb0a665d0dc`, commit `34ee98e346e6c8f6586fa3a67db5ba2380403bc3`; Steven Rostedt key
`5ED9A48FC54C0A22D1D0804CEBC26CDB5A56DE73`, signing subkey `514B0EDE3C387F944FB3799329E574109AEBFAAA` from kernel.org
`pgpkeys.git`). The snapshot's files equal `git archive` of the tag; its sha256 was recorded at pin time.
`make libtraceevent.a` and the `.pc` file with `prefix=/usr libdir_relative=lib`; the archive, the four public
headers and `libtraceevent.pc` go into the package. No plugins.
- Patch 0001: `src/trace-btf.c` sorts its BTF function table with `qsort_r()`, which bionic declares from API 36
  on. Before API 36 the same comparison runs through `qsort()` and a thread-local context pointer.
- Licences: the tarball has its texts only in `LICENSES/` (LGPL-2.1 for the library, GPL-2.0 for the
  kernel-derived headers in `include/linux` and `include/asm`); they are copied as `LICENSE.LGPL-2.1` and
  `LICENSE.GPL-2.0`.

Why:
- No plugins: the module ships no shared objects (`check.py` allows ELF files only as programs in
  `$ALTDIR/libexec`). perf is static, and the NDK's static `libdl.a` is a stub whose `dlopen()` always fails
  ("libdl.a is a stub --- use libdl.so instead"). trace-cmd is dynamic and looks for plugins in the compiled-in
  `/usr/lib/traceevent/plugins` (not present on Android), `$TRACEEVENT_PLUGIN_DIR` and
  `$HOME/.local/lib/traceevent/plugins`; `trace-cmd report -N` loads none. The plugins add print handlers for
  some events; without them those events are printed from their format fields.
- A patch instead of a declaration of the `libc.a` symbol (as the bpftool recipe does for its own `qsort_r()`
  call): libtraceevent is also linked into trace-cmd, which is dynamic, and the API 35 `libc.so` has no
  `qsort_r()`.

### perf 6.18.69 (static)
Pinned at 6.18.69, the newest longterm release. 6.18.68 and 6.18.69 change files of the perf build
(`builtin-record.c`, `util/hist.c`, `util/mmap.c`, `pmu-events/jevents.py`, an arm64 Ampere event file and
`tools/lib/bpf/libbpf.c`); 6.18.66 and 6.18.67 fixed a heap overflow in `perf record` with a user-given CPU mask
(`record__mmap_cpu_mask_init` accepted index `nbits`, upstream 82b4a28e) and an out-of-bounds read in `perf machine`
(d227b45f). The six patches apply unchanged (offsets only) and the files the recipe copies exist; the sources below
were surveyed at 6.18.65.
| Source | Observed |
|---|---|
| AOSP external/linux-tools-perf | a stub whose README says "See system/extras/simpleperf/ instead"; AOSP's profiler is simpleperf (`system/extras/simpleperf`) |
| Alpine main/linux-tools | perf of Linux 7.3.5, `make -C tools ... WERROR=0 prefix=/usr perf` with every feature autodetected (binutils, elfutils, libbpf, libcap, libtraceevent, libunwind, llvm, numactl, openssl, python3, slang, zstd); three musl patches (basename include, `uint`, the missing-tips message) |
| Arch linux-tools (perf) | 7.3.6, `make -f Makefile.perf prefix=/usr lib=lib/perf perfexecdir=lib/perf WERROR=0 NO_SDT=1 BUILD_BPF_SKEL=1 PYTHON=python NO_LIBLLVM=1 PYTHON_CONFIG=python-config LIBPFM4=1`, no patches |
| Debian src:linux `debian/rules.d/tools/perf/Makefile` | `VF=1 WERROR=0 NO_GTK2=1 feature-jvmti=0 perfexecdir=lib/perf-core tipdir=share/doc/linux-perf NO_LIBCRYPTO=1 CORESIGHT=1 ... PYTHON=/usr/bin/python3` |
| OpenWrt package/devel/perf | the target kernel's perf with `NO_LIBPYTHON=1 NO_LZMA=1 NO_BACKTRACE=1 NO_LIBNUMA=1 NO_SLANG=1 NO_LIBUNWIND=1 NO_LIBZSTD=1 NO_JEVENTS=1 BUILD_BPF_SKEL= EXCLUDE_EXTLIBS="-lstdc++" EXTRA_PERFLIBS=<libstdc++.a> WERROR=0 prefix=/usr` |
| buildroot package/linux-tools (perf) | `NO_GTK2=1 NO_LIBPERL=1 NO_LIBPYTHON=1 NO_LIBBIONIC=1 NO_SHELLCHECK=1 BUILD_BPF_SKEL=0` plus `NO_*` per missing library; `depends on !BR2_STATIC_LIBS # dlfcn.h` (no static perf) |
| nixpkgs perf | `linux_latest`'s perf, `WERROR=0 NO_GTK2=1` with elfutils, slang, libtraceevent, libunwind, zlib, openssl, numactl, babeltrace, libopcodes, libpfm, zstd, libcap, python3 |
| upstream `tools/perf/Documentation/Build.txt`, `Makefile.perf`, `Makefile.config` | a static perf is built with `LDFLAGS=-static`; `Makefile.config` detects bionic (`test-bionic.c`) and then drops `-lrt` and `-lpthread`; for clang it adds `--target=$(notdir $(CROSS_COMPILE:%-=%))` (with `ARCH=arm64` and no `CROSS_COMPILE` it would force `aarch64-linux-gnu`); `tools/perf/Makefile` unexports `MAKEFLAGS`, so make-line variables reach `Makefile.perf` as environment variables |

Chosen approach: `linux-6.18.69.tar.xz` from cdn.kernel.org (the newest longterm release in kernel.org
`releases.json` at pin time; detached `.tar.sign` over the uncompressed tar, Greg Kroah-Hartman key
`647F28654894E3BD457199BE38DBBDC86092693E`; the sha256 equals kernel.org's `sha256sums.asc` entry).
`make -C tools/perf ARCH=arm64 CROSS_COMPILE=aarch64-linux-android35- CC=... WERROR=0
prefix=/system/etc/android-linux-tools LIBDW_DIR=<elfutils package>/libdw EXCLUDE_EXTLIBS=-lstdc++ NO_LIBPYTHON=1
NO_SLANG=1 NO_JVMTI=1 NO_LIBNUMA=1 NO_LIBPFM4=1 NO_BABELTRACE2=1 NO_CAPSTONE=1 NO_LIBLLVM=1 NO_LIBDEBUGINFOD=1
NO_SDT=1 NO_SHELLCHECK=1` with the static `LDFLAGS` of `ndk/lib/env.sh`; dependencies elfutils (libelf, libdw),
libtraceevent, zstd and xz (liblzma), plus the NDK `libz.a`. The kernel tree's own libbpf, libperf, libapi,
libsubcmd and libsymbol are built and linked in by perf's makefiles.
- BPF skeletons (`perf stat --bpf-counters`, `perf record --off-cpu`, `perf lock contention -b`, `perf trace`'s
  BPF syscall augmentation, `perf kwork`, `perf ftrace latency --use-bpf`, sample filters): the BPF programs are
  compiled by the NDK clang with the build directory mapped out of their BTF line info, against perf's bundled
  minimal `vmlinux.h`. The skeleton generator (bootstrap bpftool) runs on the build host; it is built first from
  the bpftool 7.8.1 release source the bpftool recipe pins, with `SKIP_CRYPTO=1` and the builder's gcc, libelf
  and zlib, because the kernel tree's `tools/bpf/bpftool` always links libcrypto and perf's own rule would hand
  the target `LDFLAGS` to its host link.
- jevents: the builder's python3 generates the arm64 PMU event tables (`pmu-events/arch/arm64`), so named events of
  the arm64 cores are compiled in. No python is linked into perf.
- C++ symbol demangling: `__cxa_demangle` from the NDK's static `libc++abi.a` (`-l:libc++abi.a`, as the ltrace
  recipe), with `EXCLUDE_EXTLIBS=-lstdc++`.
- Static link helpers: the static branch of perf's makefiles names `-lbz2` and `-lebl` for libdw (libebl is part
  of `libdw.a` since elfutils 0.177, elfutils is built without bzip2) and the pthread-barrier probe names
  `-lpthread` (part of bionic's libc); empty archives answer those names, as the ecapture recipe does for
  `-lpthread`. libelf needs `-lz` in every feature probe. perf builds libbpf with `EXTRA_CFLAGS=-fPIC` only, so the
  dependency headers come in through `CPATH`. bionic's `<sys/cdefs.h>` defines `__always_inline` without `inline`,
  so `tools/include/linux/compiler.h` keeps that definition and its unused static helpers warn; libperf and libbpf
  compile with their own `-Werror`, so that warning is passed as `-Wno-error=unused-function`. `qsort_r()`
  (`util/symbol-elf.c`) is declared for the build (`-include`; it is in the static `libc.a`, as for bpftool).
- The recipe stops unless `FEATURE-DUMP` shows libelf, libdw, libtraceevent, zlib, lzma and libzstd, the bionic
  probe built, and `.config-detected` has `CONFIG_LIBELF`, `CONFIG_LIBDW`, `CONFIG_LIBDW_DWARF_UNWIND`,
  `CONFIG_DWARF_UNWIND`, `CONFIG_LIBTRACEEVENT`, `CONFIG_TRACE`, `CONFIG_ZLIB`, `CONFIG_LZMA`, `CONFIG_ZSTD`,
  `CONFIG_LIBBPF`, `CONFIG_PERF_BPF_SKEL` and `CONFIG_CXX_DEMANGLE`.
- Patch 0001: perf's temporary files (`.gnu_debugdata` decompression, the vDSO copy, tracing data for a pipe, the
  inject guest session, decompressed kernel modules, the kcore extract) are made in `/data/local/tmp` instead of
  `/tmp`, in their fixed-size templates. `/tmp/perf-<pid>.map` (written by JIT runtimes) keeps its name.
  `/data/local/tmp` (shell shell 0771) is not sticky like `/tmp`, so the shell user can replace a name in it
  between `mkstemp()` and a later open of that name. The pipe tracing data (`util/trace-event-info.c`) is written
  through the descriptor `mkstemp()` returns; upstream opened the name again for writing. The vDSO copy (both
  `mkstemp()` sites of `util/vdso.c`), the decompressed kernel module (`filename__decompress()`, opened again by
  name in `util/dso.c` and `util/disasm.c`) and the kcore extract (`kcore_extract__create()`, passed by name to
  `objdump`) are used by name by design: their templates come from `perf_tmp_template()` (`util/dso.c`), which for
  euid 0 uses the module's root-only `/data/local/android-linux-tools/tmp` when it and its parent exist or are made
  with mode 0700, are real directories owned by root and the last is writable (the checks of `rootdir_ok()` in
  `ndk/scripts/stage.py`), and `/data/local/tmp` otherwise and for every other uid. perf makes these directories
  itself and chooses by its euid, not by `TMPDIR`. The template macros hold the longer root form, so the buffers
  they size fit either directory. The `.gnu_debugdata` file (unlinked at once) and the inject guest session stay in
  `/data/local/tmp`.
- Patch 0002: on Android, `tools/include/linux/types.h` defines `__poll_t` (bionic's `<sys/epoll.h>` uses it) and
  `tools/include/uapi/linux/in.h` hands over to bionic's own `linux/in.h` (`#include_next`), whose types match
  bionic's `<netinet/in.h>`.
- Patch 0003: the Intel PT decoder's log buffer uses bionic's `funopen()` instead of glibc's `fopencookie()`.
- Patch 0004: `util/genelf.h` (jitdump) uses glibc's expansions of the `ELF_ST_*` symbol macros, which bionic's
  `linux/elf.h` defines differently (they would expand to themselves).
- Patch 0005: runtime data under `share/perf`: the tips of `perf report` (`$ALTDIR/share/perf/tips/tips.txt`) and
  the syscall groups of `perf trace -e` (`$ALTDIR/share/perf/strace/groups/`), shipped from the source tree; the
  fallback tips directory (`DOCDIR`, upstream the build tree's `Documentation/`) is the same directory.
- Patch 0006: `perf annotate` (and the annotation in `perf report`/`perf top`) starts its objdump command line with
  `/system/bin/sh -c` on Android instead of `/bin/sh -c`.
- External programs: annotation runs `objdump` and source-line lookups (`perf report --sort srcline`,
  `perf annotate -l`) run `addr2line`, both found through `PATH` (`--objdump` and `--addr2line` name others). The
  built-in disassemblers need libLLVM or capstone and the built-in source-line lookup needs libLLVM or libbfd, none
  of which is linked. The module's GNU binutils `objdump` and `addr2line` serve them (`objdump-ng` and
  `addr2line-ng` where the installer renamed them).
- Features of the build (from `FEATURE-DUMP` and `.config-detected` of the build): libelf, libdw (DWARF line and
  variable info, `perf probe`, DWARF unwinding with `--call-graph dwarf`), libbpf with the BPF skeletons,
  libtraceevent (`perf trace`, `perf sched`, `perf kmem`, `perf lock`, tracepoint formats), jitdump, zlib, lzma, zstd
  (`perf record -z`), C++ demangling, the arm64 PMU event tables. Probes that are 0 on bionic: `backtrace` (the static
  link of bionic's `backtrace_symbols_fd()` needs `dladdr()`), `file-handle` (the probe's `struct file_handle` and
  `name_to_handle_at()` are not declared by bionic's headers at API 35), `pthread-attr-setaffinity-np` (not in
  bionic), `libaio` (no `<aio.h>`), `sdt` (no `<sys/sdt.h>`).
- Licences: the kernel's `COPYING` and the `LICENSES/` texts the compiled sources name (GPL-2.0, LGPL-2.1,
  BSD-2-Clause, Linux-syscall-note, and `LICENSES/preferred/MIT` as `LICENSE.MIT`). The SPDX tags of the compiled files: GPL-2.0-only for perf and most of
  `tools/`, GPL-2.0-or-later for the x86 instruction decoder of the Intel PT decoder, LGPL-2.1-only, (LGPL-2.1 OR
  BSD-2-Clause) for libbpf, libperf, libapi and the generated skeletons, (GPL-2.0-only OR BSD-2-Clause) for the
  BPF programs, the uapi headers with the Linux-syscall-note, (Apache-2.0 OR MIT) for
  `util/demangle-rust-v0.{c,h}` (their header blocks in `LICENSE.source-notices`).

Why:
- Static: perf resolves no host names. The kernel's libraries and libdw are linked in, so the program needs no
  files besides its tips and syscall groups.
- Left out, each needing a library this tree does not build or a feature that cannot work in a static bionic program:
  python and perl scripting (`perf script` with `-s`; perf-core scripts are not shipped), the slang TUI (`perf report`
  and `perf top` print to the terminal as with `--stdio`), GTK, libunwind (DWARF unwinding uses libdw), libnuma (`perf
  bench numa`), libpfm4, babeltrace2 (`perf data convert --to-ctf`), capstone, libbfd and debuginfod. LLVM: the tree's
  llvm recipe builds only the BPF target (`LLVM_TARGETS_TO_BUILD=BPF`, for bpftrace), so perf's libLLVM support
  (source lines and disassembly through LLVM) would not cover arm64 code; perf runs the module's `objdump` and
  `addr2line` (GNU binutils) instead.
  dlopen-based parts (`perf script --dlfilter`, libtraceevent plugins) cannot load anything, because the static
  `libdl.a` is a stub. libcap and lz4: this perf has no feature that uses them.
- `/data/local/tmp` as a fixed path (patch 0001) instead of `$TMPDIR`: perf's templates are fixed-size buffers,
  and perf needs root (or a lowered `perf_event_paranoid`) for system-wide work; `/data/local/tmp` is writable for
  root and the shell user. The files perf opens again by name go to the module's root-only directory when perf runs
  as root (patch 0001), so the shell user cannot swap root's files in `/data/local/tmp`.
- The build-id cache is `$HOME/.debug` (or `$PERF_BUILDID_DIR`); when it cannot be written (root's `HOME` is
  often `/`), `perf record` goes on without caching (`perf record --no-buildid-cache` skips it).

### libtracefs 1.8.4 (library for trace-cmd)
| Source | Observed |
|---|---|
| AOSP external/libtracefs | METADATA `libtracefs-1.8.1`; Soong `cc_library` of `src/*.c` (`-D_GNU_SOURCE`), the static variant links libtraceevent statically |
| Alpine community/libtracefs | 1.8.3, meson `--default-library=shared`, no patches [U] |
| Arch libtracefs | 1.8.4, plain make; two patches (Documentation include path, `$(LDFLAGS)` for sqlhist) |
| Debian libtracefs | 1.8.3-1 (sid), plain make `all doc` with `libdir_relative=lib/<multiarch>` |
| OpenWrt package/libs/libtracefs | 1.8.3, plain make, `.a` and `.so` |
| buildroot package/libtracefs | 1.8.4, meson `-Ddoc=false -Dsamples=false -Dutest=false` |
| nixpkgs libtracefs | 1.8.4, meson, no patches |

Chosen approach: the git.kernel.org snapshot of the signed tag `libtracefs-1.8.4` (tag object
`067f9a81520dd98361fc762b36e204babbf0a443`, commit `85030efcf90a775f07453d7eab835681c0ad7187`, Steven Rostedt's key
as for libtraceevent); the snapshot's files equal `git archive` of the tag. `make libtracefs.a` and the `.pc` file
with `prefix=/usr libdir_relative=lib`, against libtraceevent through pkg-config. No patches. Licence: the
library's sources are LGPL-2.1; the text is in `LICENSES/` only and is copied as `LICENSE.LGPL-2.1`.

### trace-cmd 3.4 (dynamic)
| Source | Observed |
|---|---|
| AOSP external/trace-cmd | METADATA `trace-cmd-v3.3.1`; Soong: `libtracecmd` with zlib only, `-D__bswap_64=__swap64 -D_GNU_SOURCE -DPERF -DVSOCK`; programs with `-DNO_AUDIT -DVSOCK -Dstrstrip=strstrip_trace`; `trace-cmd` (vendor) and `trace-cmd_static` (`static_executable: true`) |
| Alpine testing/trace-cmd | 3.3.1, meson, audit and zstd, no patches [U] |
| Arch trace-cmd | 3.4, `make prefix=/usr libdir_relative=lib all libs`, audit, zlib, zstd, python bindings; two patches (bash completion install, python3 shebang) |
| Debian trace-cmd | 3.4-2 (sid), plain make, zstd and python bindings; `0001-Revert-trace-cmd-Add-rpath-libdir-for-trace-cmd-to-f.patch` drops `-Wl,-rpath=$(libdir)` from the program's link |
| OpenWrt package/devel/trace-cmd | 3.3.3, `NO_PYTHON=1 NO_AUDIT=1 NO_LIBZSTD=1 prefix=/usr`, zlib |
| buildroot package/trace-cmd | 3.4, plain make `prefix=/usr etcdir=/etc`, optional audit and python; `depends on !BR2_STATIC_LIBS # dlopen()` |
| nixpkgs trace-cmd | 3.4, plain make with libtraceevent, libtracefs and zstd |

Chosen approach: the git.kernel.org snapshot of the signed tag `trace-cmd-v3.4` (tag object
`679e33631371eec676561dd884898d473568558c`, commit `3ce20923b3efa60d417da7acc8a327615fbd1419`, Steven Rostedt's key as
for libtraceevent); the snapshot's files equal `git archive` of the tag. `make trace-cmd` with `CC` of the NDK,
`CFLAGS` from the environment (the Makefile appends its feature defines to it) plus `-D__bswap_64=__swap64` (glibc's
name; bionic's `__swap64`, as AOSP's Android.bp), `prefix=/usr libdir_relative=lib LPTHREAD= LRT= NO_AUDIT=1
NO_PYTHON=1`. libtracecmd (built by the Makefile), libtracefs, libtraceevent and zstd are linked statically, zlib
from the system `libz.so` (the Makefile detects zlib with a test link; `trace-cmd record` compresses trace data
with zstd, the available algorithm with the lowest weight, and reads zlib- or zstd-compressed files). VSOCK (agent and
host/guest tracing over vsock) and ptrace support are built; `linux/perf_event.h` is found, so `-DPERF` is set.
- Patch 0001: no `-Wl,-rpath=$(libdir)` in the program's link (Debian's revert of upstream commit `9db37044`); a
  RUNPATH is not wanted in a module program.
- Patch 0002: the decompressed CPU and latency data of a compressed `trace.dat` go to mkstemp() files from
  `/data/local/tmp/trace_cpu_dataXXXXXX` instead of `/tmp/...`, in a buffer sized by the template (it was fixed at
  26 bytes).
- Patch 0003: before API 36, `pthread_getaffinity_np()`/`pthread_setaffinity_np()` of the time synchronisation code
  are served by `sched_getaffinity()`/`sched_setaffinity()` on the thread's kernel task id (`pthread_gettid_np()`).
- Licences: `LICENSES/GPL-2.0` (the program; `COPYING` only points to it) and `COPYING.LIB` (LGPL-2.1, libtracecmd).

Why:
- Dynamic: `trace-cmd record -N host:port` and `trace-cmd listen` resolve host names with `getaddrinfo()`, which
  needs netd (the tree's linkage rule).
- Unchanged `/tmp` and `/var` sites: `trace-cmd setup-guest` (a host command that runs virsh,
  `/tmp/pipexmlXXXXXX`); the message cache of the agent/listen protocol (`/tmp/trace_msg_cacheXXXXXX`, used only
  where `memfd_create()` is missing; bionic has it); the pid files of `trace-cmd record --daemonize`
  (`/var/run/trace-cmd-record.pid`) and `trace-cmd listen -D` (`/var/run/trace-cmd-net.pid`), compiled-in
  `VAR_DIR=/var`. Android has no `/var`: trace-cmd prints the open error and runs without the pid file.
- `strstrip`: AOSP renames trace-cmd's `strstrip()` (`-Dstrstrip=strstrip_trace`); the NDK link here has no
  second definition, so no rename is needed.
- No audit (no libaudit recipe; `trace-cmd profile` uses it to print system call names instead of numbers), no
  python bindings.

### stress-ng 0.22.03 (static)
| Source | Observed |
|---|---|
| AOSP | absent (the repository index has no stress-ng) |
| upstream `README.md`, `README.Android` | README.md's static build for Android: `CC=aarch64-linux-android<API>-clang`, `STATIC=1 make`; README.Android describes older GCC cross builds (`STATIC=1 make ARCH=arm`) |
| Alpine community/stress-ng | 0.22.02, plain `make`, judy, libaio, libbsd, lksctp-tools, zlib [U] |
| Arch stress-ng | 0.22.02, plain `make`, many optional libraries (acl, apparmor, gmp, judy, kmod, libbsd, libjpeg-turbo, lksctp-tools, mpfr, xxhash), no patches |
| Debian stress-ng | 0.22.02-1 (sid), plain make [U] |
| OpenWrt packages utils/stress-ng | 0.22.01, `KERNEL=Linux`, optional libraries switched off with empty `LIB_*=` variables |
| buildroot package/stress-ng | 0.21.02, `PRESERVE_CFLAGS=1` |
| nixpkgs stress-ng | 0.22.02, plain make |

Chosen approach: the GitHub tag archive of the signed tag `V0.22.03` (tag object
`38dc7ca1e261518c2413b7ba9b41356d83a00e3e`, commit `a1730eb8ba7b64485869684912a95b582f9ff376`, Colin Ian King key
`7062DAA4F001B9C6616700CF68C287DFC6A80226`); the archive's files equal `git archive` of the tag. `make stress-ng
STATIC=1 KERNEL=Linux PRESERVE_CFLAGS=1` with the NDK clang and the flags of `ndk/lib/env.sh` (`KERNEL` is pinned
instead of the build host's `uname -s`; `SOURCE_DATE_EPOCH` replaces the build time). No dependencies: of the
optional libraries that `Makefile.config` probes by linking, only the NDK's zlib (and libatomic) are found.
- Patch 0001: on bionic, `struct ioctl_termios` of `stress-dev.c` is `struct termios`, which bionic takes from
  the kernel's `asm/termbits.h` itself (the upstream rename of that header's struct would leave `ioctl_termios`
  undefined). `stress-pty.c` needed the same until 0.22.03 moved its termios ioctls to `core-ioctl.c` (upstream
  commit 93b4efe3).
- Patch 0002: the AF_UNIX socket names of the socket stressors (`core-net.c`; `sockfd`, and `sock`, `udp`, `dccp`
  with the unix domain) and of the syscall stressor's client socket are made in the temp-path instead of `/tmp`;
  a name longer than `sun_path` fails the socket stressors with a message (the syscall stressor's measurement of
  that call returns an error and the stressor goes on).
- Licence: `COPYING` (GPL-2.0); the sources are GPL-2.0-or-later.

Why:
- Static: no stressor in this build resolves host names (`stress-ovpn.c`'s `getaddrinfo()` is compiled only with
  libnl, which is not linked).
- Not detected on bionic: the `HAVE_LIB_PTHREAD` probe needs `pthread_cancel()`, which bionic does not have, and the
  `HAVE_LIB_RT` probe needs POSIX AIO and message queues (`<aio.h>`, `<mqueue.h>`), which bionic does not have.
  Stressors that need them are compiled as stubs that say what they were built without ("built without librt,
  threads.h or pthread support" and similar). Empty `libpthread.a`/`librt.a` archives do not change that (the
  probes fail on the missing functions), so none are added.
- Temporary files and, with patch 0002, the AF_UNIX sockets go to `--temp-path`, default the current directory
  (upstream's default; Android's `/` is read-only, so run it from a writable directory such as `/data/local/tmp` or
  pass `--temp-path`).

## v2.9 additions

Sources surveyed on 2026-11-29: AOSP `platform/external/*` (main), termux-packages (master
`9d676c27ee7ba1cae52a2494457601428647177d`), Alpine aports (master `f99db786ee4096eedf6d4c98dfde27fcdb992e38`),
buildroot (master `d9930fb95d38ff2418a79f49807ae7e7f985b258`), OpenWrt packages (master
`5ab7c340f62e7f49d431d483b4d276a96083180f`), nixpkgs (master `9209d6b2b5e2a0eab6eb91a5d979f9b648c853ea`,
`pkgs/by-name`), Debian (sid, sources.debian.org) and the upstream sources.

### arp-scan 1.10.0 (dynamic)
| Source | Observed |
|---|---|
| AOSP | no `platform/external/arp-scan` |
| termux-packages root-packages/arp-scan | 1.10.0 from the GitHub tag archive; copies hsearch sources based on FreeBSD's (`hcreate.c`, `hsearch_r.c`, `search.h`, ...) into the tree and patches `Makefile.am` and `arp-scan.h` to use them, then `autoreconf -fi` |
| Alpine community/arp-scan | 1.10.0, release asset, plain configure with `--sysconfdir=/etc`; same sha512 as the pinned file |
| buildroot package/arp-scan | 1.10.0, release asset (same sha256), `LIBS` from `pcap-config --static --additional-libs`, `--with-libcap`/`--without-libcap` by the libcap option |
| OpenWrt packages net/arp-scan | 1.10.0 from the GitHub tag archive, `+libpcap` |
| nixpkgs arp-scan | 1.10.0, `remove-install-exec-hook.patch`, GPL-3.0 |
| Debian arp-scan | 1.10.0-2 (sid) |
| upstream `README`, `arp-scan.1`, `mac-vendor.5` | `ieee-oui.txt` is read from `PKGDATADIR`, `mac-vendor.txt` from `PKGSYSCONFDIR` (`Makefile.am`: `$(pkgdatadir)` and `$(sysconfdir)/arp-scan`); `--ouifile`/`--macfile` override them; `get-oui` updates the OUI list from the IEEE |

Chosen approach: the release asset `arp-scan-1.10.0.tar.gz` (it has `configure`, so no autoreconf).
`configure_std --datadir=$ALTDIR/share --sysconfdir=$ALTDIR/share --with-libcap=yes`, `make arp-scan`. Both data
files of the tarball are installed as runtime data into `$ALTDIR/share/arp-scan`, the compiled-in path of both, so
arp-scan needs no option and nothing is downloaded. `get-oui` and `arp-fingerprint` are not shipped.
- Licence: `COPYING` (GPL-3.0); the sources are GPL-3.0-or-later, except `mt19937ar.c` and `mt19937ar.h`
  (BSD-3-Clause; their header blocks in `LICENSE.source-notices`).

Why:
- Dynamic: `get_host_address()` resolves target names with `getaddrinfo()` (unless `--numeric`), and
  `--resolve` uses `getnameinfo()`.
- The termux hsearch copies are not needed: bionic has `hcreate()`/`hsearch()` since API 28, below the API 35
  floor.
- libcap is a dependency because arp-scan's `limit_capabilities()` only exists with it (`HAVE_LIBCAP`); the
  libcap recipe is already built for capsh and mtr.
- The OUI list is the one released with 1.10.0 and covered by the tarball's sha256; a newer list can be passed
  with `--ouifile`.

### ngrep 1.49.0 (dynamic)
| Source | Observed |
|---|---|
| AOSP | no `platform/external/ngrep` |
| termux-packages | no `packages/ngrep` or `root-packages/ngrep` |
| Alpine main/ngrep | 1.49.0, GitHub tag archive (same sha512 as the pinned file), `--enable-pcre2 --enable-ipv6`, licence "custom" |
| buildroot package/ngrep | 1.49.0, GitHub tag archive (same sha256), `--with-pcap-includes`, `--enable-pcre2`, `--disable-dropprivs`; licence "BSD-4-Clause-like, BSD-3-Clause (tcpkill)" |
| OpenWrt packages | no `net/ngrep` |
| nixpkgs ngrep | 1.49.0, `--enable-ipv6 --enable-pcre2 --disable-pcap-restart --with-pcap-includes=...` |
| Debian ngrep | 1.49.0+ds-1 (sid) |

Chosen approach: the GitHub tag archive of `v1.49.0`. `configure_std --enable-pcre2 --enable-ipv6
--disable-container-resolution --with-pcap-includes=$DEPROOT/include`, then `make`. configure takes the PCRE2
flags from `pcre2-config --cflags-posix/--libs-posix`; the recipe passes a small script for that
(`NGREP_PCRE2_CONFIG_SCRIPT`) that names the static libraries of the pcre2 recipe in the private sysroot.
- Licence: `LICENSE` (ngrep's own terms, with an advertising clause: `LicenseRef-ngrep`).

Why:
- Dynamic: libpcap's `pcap_compile()` resolves host names of the filter (`host example.org`) with
  `getaddrinfo()`, as for tcpdump.
- PCRE2, not the bundled GNU regex 0.12: that copy is GPL-2.0-or-later, and ngrep's licence (advertising clause)
  cannot be combined with it; Alpine, buildroot and nixpkgs build with PCRE2 as well. ngrep uses PCRE2's native API
  and asks `pcre2_config(PCRE2_CONFIG_JIT)` before it JIT-compiles, so the pcre2 recipe's `--disable-jit` build
  works.
- `--disable-container-resolution`: `-r` reads container names from the Docker socket, which Android does not have.
- The privilege drop stays upstream's default (`nobody` is Android's fixed id `AID_NOBODY`, uid 9999).

### nethogs 0.9.0 (static)
| Source | Observed |
|---|---|
| AOSP | no `platform/external/nethogs` |
| termux-packages root-packages/nethogs | 0.9.0, GitHub tag archive (same sha256 as the pinned file), meson with `-Denable-libnethogs=disabled`; `determineVersion.sh` replaced by an `echo` of the version; `CPPFLAGS+=" -Dindex=strchr -Drindex=strrchr -Dquad_t=int64_t"` |
| Alpine community/nethogs | 0.8.8, `set-version.patch` |
| buildroot package/nethogs | 0.8.8, `libpcap ncurses` |
| OpenWrt packages | no `net/nethogs` |
| nixpkgs nethogs | 0.9.0 |
| Debian nethogs | 0.9.0-1 (sid) |

Chosen approach: the GitHub tag archive of `v0.9.0`; upstream's Makefile build of the program only, `make -C src
-f MakeApp.mk nethogs VERSION=0.9.0 NCURSES_LIBS=-lncursesw` with the flags of `ndk/lib/env.sh`, plus termux's
`-Dindex=strchr -Drindex=strrchr -Dquad_t=int64_t`. libpcap and ncursesw are static, as is the NDK libc++.
- Licence: `COPYING` (GPL-2.0); the sources are GPL-2.0-or-later.

Why:
- Static: nethogs prints addresses with `inet_ntop()` and resolves no names.
- The NDK headers declare neither `index()`/`rindex()` (dropped from POSIX.1-2008) nor the BSD `quad_t`, which
  `cui.cpp` and `inode2prog.cpp` use.
- `VERSION` is passed because `determineVersion.sh` takes it from `git describe` or the directory name; the Makefile
  build needs no meson, and its `all` target would also build the test program.

### libconfuse 3.4 (library for bmon) and bmon 5.0 (static)
| Source | Observed |
|---|---|
| AOSP | no `platform/external/bmon` or `platform/external/libconfuse` |
| termux-packages packages/bmon, packages/libconfuse | bmon 5.0 from the GitHub tag archive (same sha256 as the pinned file), `./autogen.sh`, deps libconfuse, libnl, ncurses; libconfuse 3.4 |
| Alpine community/bmon, main/confuse | bmon 4.0; confuse 3.4, release asset `.tar.xz` (same sha512 as the pinned file) |
| buildroot package/bmon, package/libconfuse | bmon 4.0 (`libconfuse libnl ncurses`, `LIBS=-lpthread`); libconfuse 3.4 (same sha256 as the pinned file), `--disable-rpath` |
| OpenWrt packages net/bmon, libs/confuse | bmon 4.0 (`+libncursesw +libnl-core +libnl-route +confuse`); confuse 3.4 (same sha256) |
| nixpkgs bmon, libconfuse | bmon 4.0 (patches), libconfuse 3.4 |
| Debian bmon, libconfuse | 1:5.0-1, 3.4-1 (sid) |

Chosen approach:
- libconfuse: the release asset `confuse-3.4.tar.xz`; `configure_std --disable-examples`, `make -C src`, the static
  library and header from `src/` and `libconfuse.pc` from the top level (bmon finds it with pkg-config).
- bmon: the GitHub tag archive of `v5.0` (the release asset is the same tree without the dot files and has no
  `configure` either), `./autogen.sh`, `configure_std`, `make`. libconfuse, libnl-3/libnl-route-3 and ncursesw are
  static.
- Licences: libconfuse `LICENSE` (ISC); bmon `LICENSE.BSD` and `LICENSE.MIT`.

Why:
- Static: bmon reads interface statistics over netlink and resolves no names.
- bmon's `configure.ac` requires libconfuse and, for the netlink input, `libnl-3.0` and `libnl-route-3.0`
  (pkg-config); the libnl recipe builds both. Its configuration file is read from `$(sysconfdir)/bmon.conf`
  (`/etc/bmon.conf`), then `~/.bmonrc`.

### popt 1.19 (library for sgdisk) and GPT fdisk 1.0.10 (gdisk, sgdisk, cgdisk, fixparts; static)
| Source | Observed |
|---|---|
| AOSP platform/external/gptfdisk | main `fb2eab89b36c5143b4ef582bd80d562cb3dc0615` (METADATA: upstream commit `cb4bf320748f701a0ed835d4a410f2960f1ce0bd`); `Android.bp` builds only `sgdisk` (with `libext2_uuid`) and the fuzzer library |
| termux-packages root-packages/gptfdisk, packages/libpopt | gptfdisk 1.0.10 (same sha256 as the pinned file), plain `make`, deps libc++, libpopt, libuuid, ncurses; libpopt 1.19 (same sha256), linked with libandroid-glob, `src-libpopt.vers.patch` (symbol version script) |
| Alpine main/gptfdisk, main/popt | gptfdisk 1.0.10 (same sha512), `fix-wrong-include.patch`, `fix-musl.patch`; popt 1.19 (same sha512) |
| buildroot package/gptfdisk, package/popt | gptfdisk 1.0.10 (same sha256), util-linux, popt, ncurses; popt 1.19 (same sha256) |
| OpenWrt packages utils/gptfdisk | 1.0.10 (same sha256), `+libstdcpp +libuuid` |
| nixpkgs gptfdisk, popt | 1.0.10; 1.19 |
| Debian gdisk, popt | 1.0.10-3, 1.19+dfsg-3 (sid) |

Chosen approach:
- popt: `popt-1.19.tar.gz` from the OSUOSL mirror of ftp.rpm.org (ftp.rpm.org's HTTPS certificate does not name the
  host), `configure_std`, `make -C src`, static library and header.
- popt patch `0001-help-fix-buffer-overflows-CVE-2026-18839.patch`: the src/ hunks of upstream commits `4f5a070c`
  (allocating printf helpers) and `af6f19e5` (help printing overflows, CVE-2026-18839), regenerated against 1.19.
- GPT fdisk: upstream's Makefile, `make TARGET=linux gdisk sgdisk cgdisk fixparts` with the NDK clang++ and the
  flags of `ndk/lib/env.sh`; libuuid (util-linux recipe), popt and ncursesw static, the NDK libc++ static.
- Licences: popt `COPYING` (MIT); GPT fdisk `COPYING` (GPL-2.0). The file headers say "GNU GPL version 2" (gdisk.cc,
  sgdisk.cc, gpt.cc, ...) or "version 2 ... or any later version" (cgdisk.cc, gptcurses.cc, gptcl.cc, ...), hence
  `GPL-2.0-only AND GPL-2.0-or-later`.

Why:
- Static: no name resolution.
- `TARGET=linux` on the make command line: `ndk/lib/env.sh` exports `TARGET=aarch64-linux-android`, which the
  Makefile would otherwise take as its target OS.
- popt's glob use needs no libandroid-glob here: bionic has `glob()` since API 28. Alpine's two patches are not
  needed: `fix-wrong-include.patch` includes `<ncurses.h>` instead of `<ncursesw/ncurses.h>`, which the ncurses recipe
  provides, and `fix-musl.patch` replaces `stat64`/`off64_t`, which bionic declares.
- `sgdisk` is a plain name: where the device already has one, the installer renames the wrapper to `sgdisk-ng`.
- The popt patch: popt 1.19 (the latest release) computes the help column from the widest option without a bound;
  sgdisk's `--attributes` argument description is 77 characters, so `sgdisk --help` on a 99-column terminal reads
  past a buffer (AddressSanitizer: global-buffer-overflow in `POPT_next_char` from `singleOptionHelp`). The fix is
  on upstream master only. Neither sgdisk nor popt's own config reading calls `poptStuffArgs` or
  `poptConfigFileToString`, so CVE-2026-18739 and CVE-2026-18743 do not apply.

### age 1.4.0 (age, age-keygen; static)
| Source | Observed |
|---|---|
| AOSP | no `platform/external/age` |
| termux-packages packages/age | 1.4.0, GitHub tag archive (same sha256 as the pinned file), `go build ./cmd/age ./cmd/age-keygen ./cmd/age-inspect` |
| Alpine community/age | 1.4.0, GitHub tag archive (same sha512), Go |
| buildroot, OpenWrt packages | no `package/age`, no `utils/age` |
| nixpkgs age | 1.3.2, BSD-3-Clause |
| Debian age | 1.3.2-1 (sid) |
| Go checksum database | `filippo.io/age v1.4.0 h1:1WiolPTPrUqRHJEnqIBkUs31omwmDJTLFwVln7MHorI=`; the files of the pinned archive hash to that value (module dirhash) |

Chosen approach: the GitHub tag archive of `v1.4.0`, built like the fzf recipe: Go 1.27.3 of the builder image with
cgo, external link by the NDK clang, fully static against bionic (`-tags netgo,osusergo`; `-trimpath` as upstream's
release workflow `.github/workflows/build.yml`, which takes the version from the VCS build info; `-X
main.Version=v1.4.0`, upstream's link-time override for a build without that info). Modules pinned by `go.sum` in `$DL/go-mod`; `go mod verify`.
Only `./cmd/age` and `./cmd/age-keygen` are built.
- Licences: age `LICENSE` (BSD-3-Clause), the licence file of every linked Go module (filippo.io/edwards25519,
  filippo.io/hpke, filippo.io/nistec, golang.org/x/crypto, golang.org/x/sys, golang.org/x/term; all BSD-3-Clause)
  and of the Go toolchain, collected by `alt_go_licenses` as in the fzf recipe.

Why:
- Static: age resolves no names.
- The cgo/NDK link gives the binaries the Android ELF note and bionic's startup code, as for fzf and eCapture.
