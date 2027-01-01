# Changelog

Newest release first. Releases before v2.9-r1: README.md, section History.

- v2.9-r15: same programs as v2.9-r14 with security fixes. Run as root, fzf, vim, bash and zsh keep the temporary files
  they use again by name in the root-only `/data/local/android-linux-tools/tmp` instead of `/data/local/tmp` (bash: the
  current directory), where the shell user could replace them: the script of `fzf --popup` and the command file of `fc`
  in bash and zsh could be made to run that user's commands as root, and vim could be made to overwrite root's files.
  fzf stops with a message if that directory cannot be used, the other three go on with `/data/local/tmp`. In bash
  `[ -r ]`, `[ -w ]` and `[ -x ]` work; they were false for every file. A CA file the caller names for curl (`--cacert`,
  `CURL_CA_BUNDLE`, `SSL_CERT_FILE`, a `cacert` line in `.curlrc`) replaces the module's bundle and the system store;
  before, the system store stayed trusted beside `--cacert` and the other three had no effect. For an `https://` proxy
  with `-k` or such a file, `--proxy-capath /system/etc/security/cacerts` adds the system store.
  Updated: vim 9.2.1646 (CVE-2026-160589 to -160593 and -160641) and 7-Zip 26.07 (vulnerabilities upstream does not
  name). sqlite3 carries upstream's fixes for CVE-2026-154739 to -154742, -161338, -161339, -162305, -162306, -162312,
  -162442 and -162672 (patches 0002 to 0013), less those for CVE-2026-145754 and CVE-2026-158802 (patches 0001 and
  0002: escape sequences past the `-R` filter). `build-ndk.sh` runs 16 compile jobs by default; README names root's
  temporary directory of perf, REFERENCES matches the pins and users of age, cacert, libedit, libtraceevent and perf;
  the signal cases of the self-check's tests read one output stream.
- v2.9-r14: same programs as v2.9-r13 with updated upstream versions: age 1.4.0, android-tools 37.0.1, bind 9.20.32,
  cacert 2026-12-03, dropbear 2026.95, ecapture 2.12.2, exfatprogs 1.4.5, fatrace 0.20.0, fzf 0.76.0, iperf3 3.22.2,
  libcap-ng 1.0, libpcap 1.11.1, llvm and lldb-server 23.1.8, lz4 1.11.1, mtr 0.97, nano 9.4, nfs-utils 3.2.1, pcre2
  10.50, perf 6.18.69, ripgrep 16.0.0, sqlite 3.55.0, stress-ng 0.22.03, sysstat 12.8.1, talloc 2.6.0, tmux 3.8a, vim
  9.2.1559, xz 5.8.5 and zsh 5.9.3; these and the recipes that depend on them rebuilt (mtr with ncurses'
  wide-character declarations for its new braille graphs; the host check matches age-keygen 1.4.0's usage line).
  sqlite3 carries upstream's fix for the FTS5 use-after-free CVE-2026-152923 (patch 0001). Run as root, the tmux
  wrapper puts its socket directory in `/data/local/android-linux-tools/tmp` instead of `/data/local/tmp` (where the shell user could swap it) and
  stops with a message if that directory cannot be used; the adb wrapper run as root stops instead of keeping its key
  pair in `/data/local/tmp`, and the root self-check exits 2 instead of working there. REFERENCES says what a pin
  rests on where upstream publishes no checksum (pin sources as examples) and lists libpcap's header-notice files;
  tests cover the install_link guards and use the Harbor mirror of the Alpine image.
- v2.9-r13: same programs as v2.9-r12, all rebuilt (`ndk/lib/env.sh` and `ndk/build.sh`, which every recipe's build
  depends on, gain `install_link`): the multi-call programs `fsck.f2fs`, `mksquashfs`, `unsquashfs`, `mount.nfs` and
  `git-remote-http` are in the ZIP once, and the installer (`customize.sh`) makes their nine other names (`dump.f2fs`,
  `resize.f2fs`, `sload.f2fs`, `sqfstar`, `sqfscat`, `mount.nfs4`, `umount.nfs`, `umount.nfs4`, `git-remote-https`)
  hardlinks of them in `libexec` from the new `etc/alt-links`, stopping the install with `ln`'s error when a link
  fails; REFERENCES names libedit among the recipes whose upstream publishes no checksum.
- v2.9-r12: same programs as v2.9-r11; 22 recipes rebuilt (strace, socat, nmap, rsync, ripgrep, sqlite, the new
  libedit library, ncurses and its dependants). strace has `-k` (stack traces, libdw and libelf of elfutils); socat
  has TLS (`OPENSSL:`, `OPENSSL-LISTEN:`) and ncat `--ssl`/`--ssl-verify`, both with the OpenSSL of the openssl
  recipe; `share/terminfo` adds alacritty, foot, kitty, ghostty, st-256color, konsole-256color, gnome-256color,
  putty-256color, iterm2, wezterm, tmux-direct and screen.xterm-256color and drops rxvt-unicode and
  rxvt-unicode-256color, which ncurses 6.6 never had, and the ncurses build stops on a listed entry tic did not
  write; rsync has xattrs (`-X`) and zstd/lz4 compression; ripgrep has the PCRE2 engine (`-P`, PCRE2 10.46 bundled
  by pcre2-sys, its notices in `LICENSE.pcre2-source-notices`); the sqlite3 shell has line editing, history and
  completion with libedit 20260512-3.1 (static, BSD, with ncurses); the release script merges a main that moved
  while the release was being published and pushes again; `tests/run.sh [TREE] NAME...` runs only the named test
  files.
- v2.9-r11: same programs as v2.9-r10, all rebuilt: `ndk/build.sh`, which every recipe's build depends on, names
  all nine licence file patterns it looks for in its "NO LICENCE FILE" message; the `ndk/tools.tsv` note on the
  `dnsenv` flag names nslookup, delv and nsupdate too; the README Files list names `ndk/lib/api-site.py` and the
  host-only `ndk/scripts/upstream-check.py` and `ndk/scripts/deps.py`, its OpenSSL note names all five BIND
  programs, and its list of C++ programs adds bpftrace, patchelf, 7zz, mosh-server and mosh-client;
  `ndk/REFERENCES.md` names every recipe that uses ncurses, OpenSSL, libelf, liblzma, libcap, libzstd, liblz4 and
  libuuid; tests of the vimrc's full-path swap file names, of a release whose `.sha256` file does not match the
  ZIP, and of the licence message.
- v2.9-r10: same programs as v2.9-r9, all rebuilt: `ndk/lib/api-site.py`, which every recipe's build depends on,
  now also skips a `#define` continued onto the next line when it lists the bionic functions after API 35 (the NDK r30
  headers have none, so the configure results are unchanged); the release script matches the README History bullet
  with the tag's dots taken literally and stops unless CHANGELOG.md starts with the release's bullet; a README
  Troubleshooting section, and the README names `ndk/build.sh` and `ndk/lib/api-site.py` in the recipe cache key;
  host-only `ndk/scripts/upstream-check.py` (recipe pins against the newest upstream release; ncdu follows its 1.x
  line) and `ndk/scripts/deps.py` (the recipes a change rebuilds); tests of `api-site.py`, `manifest.py` and the curl,
  drill, dig/nmap, dropbear and tldr wrappers, and of the busybox ash containers on alpine:latest.
- v2.9-r9: OpenSSL 3.5.10 (13 Low-severity CVEs, among them CVE-2026-107493: a use-after-free in
  PEM_X509_INFO_read_bio_ex), so BIND, nmap and mosh are rebuilt; zstd 1.6.0 (CVE-2026-124851: streaming
  decompression of crafted data could expose an internal buffer), so perf, erofs-utils, squashfs-tools,
  android-tools and trace-cmd are rebuilt; perf 6.18.67 (`perf record` wrote past a bitmap for a CPU mask naming
  CPU `nbits`); sgdisk's popt carries the upstream fix of the `--help` printing overflows (CVE-2026-18839); the
  update notice's changelog link opens the new `CHANGELOG.md` (newest release first).
- v2.9-r8: curl 8.24.0 (CVE-2026-111954: use after free when a transfer follows a failed redirect) with mbedTLS
  3.6.8 (CVE-2026-115490: a TLS 1.3 handshake could complete without secret keys), so curl and git's https
  transport are rebuilt; the curl build no longer passes `--without-librtmp`, an option curl removed in 8.20.0;
  the copy of a release to the GitHub mirror reads every page of GitHub's release list.
- v2.9-r7: same programs as v2.9-r6; the installer (`customize.sh`) stops on a device whose root manager reports
  an architecture other than arm64 or an API level below 35; `alt-list NAME...` looks a tool up by its name or its
  installed name, `alt-list -v` lists versions and linkage, `alt-list -h` prints the help; the release text carries
  the ZIP's SHA-256; the builder container uses docker's bridge network instead of the host's; tests of `check.py`,
  `layout_test.py`, `alt-list` and `dns-servers`.
- v2.9-r6: same programs as v2.9-r5, all rebuilt (a recipe's build is now also keyed by the names of its patches,
  so a renamed patch rebuilds it); the installer (`customize.sh`) puts mv's own error into its message when the
  rename of a wrapper to `<name>-ng` fails, and stops the install when it cannot write the rename map that
  `alt-list` reads; README and `ndk/REFERENCES.md` corrections (Contents licence cells, the Dynamic list, what
  removal keeps, sar's data directory, make targets and licence notes).
- v2.9-r5: same programs as v2.9-r4, all rebuilt; the builder (`ndk/build.sh`) retries a download whose
  connection the server resets, stops a recipe when its patches cannot be copied next to its licence, clears a
  recipe's runtime data before it is built again, and builds a failed dependency once, listing the recipes that
  need it as failed without building them; the builder image's downloads (`ndk/Dockerfile`) and the release
  workflow's reads retry a reset connection as well.
- v2.9-r4: same programs as v2.9-r3; perf run as root makes the temporary files it opens again by name (the vDSO
  copy, decompressed kernel modules, the kcore extract) in the module's root-only
  `/data/local/android-linux-tools/tmp` instead of `/data/local/tmp`, where the shell user could swap them; the
  module ships musl's `COPYRIGHT` for the musl-derived code of mount.cifs and util-linux and the header notices of
  nmap's `nbase/nbase_misc.c` and of ldns' `rbtree.c`, `rbtree.h`, `radix.h` and `duration.h`; the licence fields
  add MIT (cifs-utils), BSD-2-Clause (ldns), Zlib (rsync, ncdu, rizin) and CC-PDDC (rizin); the note of iftop patch
  0004 names the right thread (packet capture, not the resolver).
- v2.9-r3: same programs as v2.9-r2; liburcu's licence data adds LicenseRef-Boehm-GC and the module ships its
  text and the header notices of the linked `uatomic` headers, and tcpdump's `LICENSE.source-notices` adds the
  notice of `print-rx.c`; the header notices of files that no shipped program links are dropped: rizin's
  `sdb/src/diff.c` and zstd `threading.h`, util-linux's `libuuid/src/parse.c`, dropbear's `progressmeter.c`,
  `fake-rfc2553.c`, `svr-authpam.c`, `gcm.c` and `cli-readconf.c`, zsh's `openssh_bsd_setres_id.c` and
  e2fsprogs' `lib/et/com_right.c`.
- v2.9-r2: same tools as v2.9-r1; the module ships the licence texts of linked code that were missing: the bundled
  PCRE2, libdnet, LIBLINEAR and Lua of nmap, git's reftable, vim's xdiff and libvterm, picocom's linenoise, rsync's
  popt, lz4, liburcu, strace, trace-cmd and iputils texts the top-level files point to, e2fsprogs' libuuid, the
  kernel's GPL-2.0 and syscall note for ecapture, dropbear's LibTomCrypt and LibTomMath, libiberty's LGPL-2.1 for
  binutils and gdbserver, mtr's BSD notice, rizin's lz4, the GPL-2.0 text for zsh's GPL completion functions, the
  MIT text for amneziawg-tools, wireguard-tools, iproute2 and perf, and the notices that live only in the source
  headers of linked files (`LICENSE.source-notices`) of 43 recipes: amneziawg-tools, arp-scan, bind, binutils,
  bmon, bpftrace, cereal, curl, dropbear, e2fsprogs, erofs-utils, f2fs-tools, fio, gdbserver, git, iftop, iperf3,
  iproute2, iw, ldns, libevent, libpcap, libtirpc, liburcu, libuv, lldb-server, llvm, ncdu, nfs-utils, nmap,
  openssl, perf, ripgrep, rizin, rsync, strace, tcpdump, tmux, util-linux, vim, wireguard-tools, zstd and zsh;
  the licence data of nmap, vim, picocom, rsync, gdbserver, mtr, libbpf-tools, dropbear, zsh and 27 more recipes
  (`ndk/REFERENCES.md`, "Header notices of compiled files") names those licences; the note of the stress-ng socket
  path patch is reworded.
- v2.9-r1: adds arp-scan 1.10.0, ngrep 1.49.0, nethogs 0.9.0, bmon 5.0, gdisk/sgdisk/cgdisk/fixparts (gptfdisk 1.0.10) and age 1.3.2
