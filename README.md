> 🏠 **Home:** [git.digtvbg.com/ivangotoy/android-linux-tools](https://git.digtvbg.com/ivangotoy/android-linux-tools)\
> 🔄 **Mirror:** [github.com/ivangotoy/android-linux-tools](https://github.com/ivangotoy/android-linux-tools) (read-only)

# Android Linux tools

A root module that adds Linux userspace tools (netfilter, iproute2, WireGuard/AmneziaWG, Wi-Fi (iw), tracing and
debugging (strace, ltrace, fatrace, gdbserver, lldb-server, eu-stack), packet capture, BPF tracing (bpftool, bpftrace
with its tool scripts, the bcc libbpf-tools, eCapture), reverse engineering (rizin), ELF tools (GNU binutils,
elfutils, patchelf), device trees (dtc), EROFS, SquashFS, ext4, F2FS, exFAT and FAT tools, Android platform tools
(adb, fastboot, sparse and super image tools), git, ripgrep, fd, fzf, ncdu, picocom, an NFS mount helper, util-linux
programs (nsenter, unshare, losetup, dmesg, ...), nmap, OpenSSL, an SSH client and server (dropbear), mosh, DNS and
network diagnostics, storage benchmarks (fio), compression and archivers (Info-ZIP zip/unzip, 7-Zip), editors (nano,
vim), shells (bash, zsh), offline tldr pages (tealdeer), Linux perf, trace-cmd, stress-ng,
ARP scanning (arp-scan), packet grep (ngrep), bandwidth per process (nethogs), bandwidth per interface (bmon), GPT partitioning (gdisk, sgdisk, cgdisk, fixparts) and file encryption (age))
to rooted aarch64 Android phones. Every
program is compiled from upstream source with the Android NDK for bionic (`aarch64-linux-android`, API 35).
The module does not depend on any particular device. It runs nothing at boot (no `post-fs-data.sh`,
`service.sh` or other boot script), and installing it changes nothing on the device except the files the root
manager mounts from its `system/` tree.

- Module id `android-linux-tools`, module directory `/data/adb/modules/android-linux-tools`.
- Version `v2.M-rN`, versionCode `major*100000 + minor*1000 + N` (`v2.6-r1` = `206001`), set in `ndk/build.conf`.
- One ZIP (see "One ZIP"); tool list in "Contents".

## Install

- In the root manager app: Modules, Install from storage, pick the ZIP. Then reboot.
- Command line, as root: `ksud module install /sdcard/Download/android-linux-tools-<version>.zip` (KernelSU).
  Magisk (`magisk --install-module ZIP`) and APatch (`apd module install ZIP`) have the same module interface.
- Upgrading: install the new ZIP over the old one and reboot. The installer recognises wrappers of this
  module (also of v1/v2.0/v2.1) and never renames them as device binaries. No other module is touched.
- Removing: remove the module in the root manager and reboot; its `uninstall.sh` then deletes
  `/data/local/android-linux-tools` (root's adb key pair, tldr cache and temporary files), which an upgrade keeps.
  Kept, to be deleted by hand when no longer needed: `/data/local/dropbear` (dropbear's host keys and
  `authorized_keys`, and dbclient's `known_hosts` and identity when `HOME` is unset, `/` or not writable; see
  dropbear below) and sysstat's daily files in `/data/local/var/log/sa`.
- The ZIP has the standard Magisk `META-INF/com/google/android/update-binary`; KernelSU and APatch use their own
  installer and run the same `customize.sh`. It uses only `ui_print`, `abort`, `set_perm` and `set_perm_recursive`
  (with fallbacks if they are missing) and no manager-specific command (`ndk/scripts/check.py` enforces that).
- The installer stops (abort, nothing installed) when the root manager reports a device architecture (`ARCH`) other
  than `arm64` or an Android API level (`API`) that is not a number or is below 35, the level every program is built for (`ndk/lib/env.sh`;
  `ndk/scripts/stage.py` writes it into `customize.sh`). A check is skipped when the manager does not set its variable.
- A program that picks its mode from the name it is run under (`fsck.f2fs` as `dump.f2fs`, `resize.f2fs`,
  `sload.f2fs`; `mksquashfs` as `sqfstar`; `unsquashfs` as `sqfscat`; `mount.nfs` as `mount.nfs4`, `umount.nfs`,
  `umount.nfs4`; `git-remote-http` as `git-remote-https`) is in the ZIP once. `customize.sh` makes each other name
  a hardlink of it in `libexec/` (the list is `etc/alt-links`) before it sets owners, modes and labels, and stops the
  install (abort, with `ln`'s error) when a link cannot be made.

Root managers: KernelSU (with a metamodule such as NoMount or meta-overlayfs), Magisk and APatch; how each
mounts the module's files is in `ndk/REFERENCES.md`, "Runtime layout".

## Runtime layout

`/data/adb` is `0700 root`, so nothing a tool needs at run time is read from the module directory. Every
runtime file is in the module's `system/` tree, which the root manager mounts over `/system`:

| Module path | Device path | Contents |
|---|---|---|
| `system/bin/` | `/system/bin` | wrappers and `alt-list` (names after the `-ng` rule) |
| `system/etc/android-linux-tools/libexec/` | `$ALTDIR/libexec` | every ELF program (other names of a multi-call program: hardlinks `customize.sh` makes) |
| `system/etc/android-linux-tools/share/terminfo/` | `$ALTDIR/share/terminfo` | terminfo (compiled-in default of ncurses) |
| `system/etc/android-linux-tools/etc/ssl/cert.pem` | `$ALTDIR/etc/ssl/cert.pem` | Mozilla CA bundle (curl, OpenSSL default) |
| `system/etc/android-linux-tools/etc/ssl/openssl.cnf` | `$ALTDIR/etc/ssl/openssl.cnf` | default configuration of the `openssl` CLI |
| `system/etc/android-linux-tools/share/nmap/` | `$ALTDIR/share/nmap` | nmap data files, NSE scripts and nselib (compiled-in data directory) |
| `system/etc/android-linux-tools/share/ltrace/` | `$ALTDIR/share/ltrace` | ltrace prototype files (`libc.so.conf`, `syscalls.conf`, ...) |
| `system/etc/android-linux-tools/share/bpftrace/tools/` | `$ALTDIR/share/bpftrace/tools` | bpftrace's upstream tool scripts (`tools/*.bt`) |
| `system/etc/android-linux-tools/share/git-core/` | `$ALTDIR/share/git-core` | git templates (`templates/`), git's shell-script commands and their libraries, `mergetools/` |
| `system/etc/android-linux-tools/etc/gitconfig` | `$ALTDIR/etc/gitconfig` | git's system-wide configuration: aliases that run the script commands |
| `system/etc/android-linux-tools/share/rizin/` | `$ALTDIR/share/rizin` | rizin data files (sdb databases, magic, themes, ...; compiled-in data directory) |
| `system/etc/android-linux-tools/share/vim/` | `$ALTDIR/share/vim` | Vim runtime files (syntax, ftplugin, indent, colors, autoload, plugin, pack, doc, spell, tutor, ...; compiled-in `$VIM` and `$VIMRUNTIME`) |
| `system/etc/android-linux-tools/share/zsh/functions/` | `$ALTDIR/share/zsh/functions` | zsh's function library (completion, prompts, VCS_Info, Zle widgets, ...; compiled-in `fpath`) |
| `system/etc/android-linux-tools/share/tldr/` | `$ALTDIR/share/tldr` | English tldr-pages (`pages.en/<platform>/*.md`, tealdeer's cache layout) for `tldr` without a download |
| `system/etc/android-linux-tools/share/perf/` | `$ALTDIR/share/perf` | `perf report` tips (`tips/tips.txt`) and the syscall groups of `perf trace -e` (`strace/groups/`) |
| `system/etc/android-linux-tools/share/arp-scan/` | `$ALTDIR/share/arp-scan` | arp-scan's IEEE OUI list (`ieee-oui.txt`) and `mac-vendor.txt` (compiled-in default of both) |
| `system/etc/android-linux-tools/etc/netconfig` | `$ALTDIR/etc/netconfig` | libtirpc's transport database for `mount.nfs` |
| `system/etc/android-linux-tools/etc/alt-tools.map` | `$ALTDIR/etc/alt-tools.map` | rename map written by `customize.sh`, read by `alt-list` |
| `system/etc/android-linux-tools/etc/alt-links` | `$ALTDIR/etc/alt-links` | `NAME TARGET` lines: the other names `customize.sh` hardlinks in `libexec/` |
| `system/etc/android-linux-tools/share/android-linux-tools/` | `$ALTSHARE` | `dns-servers`, `origins.txt`, `MANIFEST.json`, `phone-test.sh` |
| `module.prop`, `customize.sh`, `uninstall.sh`, `META-INF/`, `share/licenses/` | `/data/adb/modules/android-linux-tools` | module metadata, install/removal scripts and licences only |

`ALTDIR=/system/etc/android-linux-tools`, `ALTSHARE=$ALTDIR/share/android-linux-tools`. A wrapper is a small
`#!/system/bin/sh` script that sets `ALTDIR`, `TERMINFO` and (if unset) `TMPDIR=/data/local/tmp` and execs
`$ALTDIR/libexec/<program>`; it contains no `$MODDIR` or `/data/adb` path. A `TMPDIR` the caller set is kept,
except the module's root-only `/data/local/android-linux-tools/tmp` when the caller cannot write it (then
`/data/local/tmp`). With `TMPDIR` unset, `mkfs.erofs`, `iperf3` and `eu-readelf` run as root use
`/data/local/android-linux-tools/tmp` (created 0700; `/data/local/tmp` if that fails). An adb shell already sets
`TMPDIR=/data/local/tmp`; a root shell that keeps that value also keeps it for these tools. `customize.sh` sets everything
root:root with SELinux context `u:object_r:system_file:s0`: `0755` for directories, programs and scripts, `0644`
for data. `/system/etc` exists on every device, so no new top-level `/system` directory is needed; sources in
`ndk/REFERENCES.md`, "Runtime layout".

## Non-root use

Because wrappers and runtime files are under `/system` (readable and executable by every uid), the tools
also run without root (`adb shell`, Termux, apps), with the permissions of the calling user. Operations that need root or capabilities (nft, ipset, conntrack, `bpftool prog list`, creating links with
`ip-ng`/`awg`, tcpdump capture, ...) still need `su`.

## Never shadowing device binaries: the `-ng` rule and `alt-list`

1. Some tools always ship with an `-ng` suffix, because the upstream tool is wanted next to the stock Android
   one: `ip-ng tc-ng ss-ng ethtool-ng blkid-ng e2fsck-ng mke2fs-ng tune2fs-ng resize2fs-ng fsck.f2fs-ng
   dump.f2fs-ng traceroute-ng arping-ng tracepath-ng nsenter-ng unshare-ng`. For example, `tc-ng` parses CAKE options and the stock
   `tc` does not.
2. Every other wrapper is checked at install time. `customize.sh` looks for each name in `/system/bin
   /system/xbin /system_ext/bin /product/bin /vendor/bin /vendor/xbin /odm/bin /apex/*/bin`. If the device
   already has that name, the wrapper is renamed to `<name>-ng` (or `<name>-ng-ng` if that is also taken) and
   the installer prints the rename; if a rename fails, the installer stops (`abort`, with mv's error) instead of
   installing a wrapper under the device's name, and it also stops if it cannot write the rename map that
   `alt-list` reads. Files of this module are recognised by the `ALTDIR=` (v2.2+) or `MODDIR=`
   (older versions) line in their first 400 bytes, so an upgrade never renames a wrapper because
   of the previous version's copy (`check.py` requires that marker in every wrapper).
3. `alt-list` prints the installed command names and marks the renamed ones; `alt-list -r` prints only the
   renames; `alt-list -m` prints the map (`tool installed-name device-path-or--`); `alt-list -v` prints
   `installed-name version linkage` per command (`-` where not known, as for `alt-list` itself, from `origins.txt`);
   `alt-list NAME...` looks up each tool by its name or its installed name (installed name, rename, version,
   linkage; exit 1 when one is not installed by this module); `alt-list -h` prints the help.

The set of command names can therefore differ between phones (for example `curl` becomes `curl-ng` on a
phone that ships a `curl`). Use `alt-list` to see what a phone has, and `alt-list curl` to find what `curl` is
installed as.

## Troubleshooting

- A command is not found after the install: the root manager mounts the module's `system/` tree at the next boot,
  so reboot first. After the reboot `ls /system/etc/android-linux-tools/libexec` lists the programs; if it does not,
  the root manager did not mount the module's `system/` tree (how each root manager mounts it: `ndk/REFERENCES.md`,
  "Runtime layout").
- A command is not found under its usual name: the device has a program of that name, so the installer renamed
  the module's to `<name>-ng` (see "Never shadowing device binaries"). `alt-list NAME` prints what NAME is installed
  as, `alt-list -r` lists every rename.
- `drill`, `dig`, `host` or `nslookup` reach no DNS server or the wrong one: without a server argument they use the DNS
  servers of the active default network, which
  `sh /system/etc/android-linux-tools/share/android-linux-tools/dns-servers` prints (nothing when none is known).
  Name a server to use another one: `drill example.com @192.0.2.53`, `dig @192.0.2.53 example.com`.
- `mksquashfs` appending to an image fails writing its recovery file: root's `HOME` is often `/`, which is not
  writable; pass `-recovery-path DIR` (see "Build and runtime details", filesystem images).
- `perf annotate`, `perf report` or `perf top` use the device's `objdump`/`addr2line`: the installer renamed the
  module's to `objdump-ng`/`addr2line-ng`; pass `--objdump=objdump-ng` and `--addr2line=addr2line-ng` (see perf
  under "Build and runtime details").
- `bpftrace` refuses `kprobe:` probes with "No matches": the kernel has no `CONFIG_FUNCTION_TRACER`; see bpftrace
  under "Build and runtime details" for `--unsafe`.
- `sar` finds no data: sadc writes its daily files to `/data/local/var/log/sa`, which it does not create; run
  `mkdir -p /data/local/var/log/sa` once.
- Self-check: `sh /system/etc/android-linux-tools/share/android-linux-tools/phone-test.sh` checks the installed
  module and prints a `PASS`, `FAIL` or `SKIP` line per check (`SKIP` for example when the kernel lacks a feature
  or the device is offline). As root it runs every check and then the non-root checks again as uid 2000; as another user
  (or with `--nonroot`) only the non-root checks. It exits 0 when no check failed. The root run works in
  `/data/local/android-linux-tools/tmp` and exits 2 if it cannot use that directory.

## One ZIP

Since v2.3-r1 the module is a single ZIP, `android-linux-tools-<ver>.zip`, with every tool (including bpftool, built without
LLVM, and bpftrace with its statically linked LLVM/clang). Up to v2.2-r2 there were two flavours,
`android-linux-tools-<ver>.zip` (`lite`) and `android-linux-tools-full-<ver>.zip` (`full`); since v2.1 they had
the same programs and differed only in metadata (up to v2.0 the full flavour added the Alpine bpftool with
libLLVM, about 172 MB). The module id is unchanged, so the ZIP installs over either flavour like any upgrade;
`module.prop` and `MANIFEST.json` no longer have a `flavour` field.

## Contents (v2.9-r15)

287 commands plus `alt-list`, 263 ELF programs in `libexec` after the install (254 files in the ZIP, 9 of the
names are hardlinks `customize.sh` makes); there is no `lib/` directory. Sizes are of the stripped
`$ALTDIR/libexec/` programs. Linkage `dynamic` = PIE against the system `libc.so`/`libm.so`/`libdl.so`
(`libz.so` for curl, nmap, dropbear, ltrace, fio, git, trace-cmd and the android-tools programs) only, every third-party library
linked in statically. Four more programs are in `libexec` without a command of their own: `mtr-packet`, `sadc`
(started by `sar`) and `git-remote-http`/`git-remote-https` (started by `git`). Generated from
`dist/MANIFEST-v2.json` of the v2.9-r15 build.

| ZIP | Bytes | Unpacked |
|---|---|---|
| `android-linux-tools-v2.9-r15.zip` | 218272748 | 520.2 MB |

| Command | Recipe | Version | Linkage | libexec (KB) | Licence (SPDX) |
|---|---|---|---|---|---|
| `nft` | nftables | 1.1.7 | dynamic | 938 | GPL-2.0-only |
| `ipset` | ipset | 7.24 | dynamic | 156 | GPL-2.0-only |
| `conntrack` | conntrack-tools | 1.4.9 | static | 438 | GPL-2.0-or-later |
| `nfct` | conntrack-tools | 1.4.9 | static | 277 | GPL-2.0-or-later |
| `wg` | wireguard-tools | 1.0.20260223 | dynamic | 78 | GPL-2.0-only AND MIT |
| `bridge` | iproute2 | 7.3.0 | dynamic | 112 | GPL-2.0-or-later AND MIT |
| `ip-ng` | iproute2 | 7.3.0 | dynamic | 599 (=ip) | GPL-2.0-or-later AND MIT |
| `tc-ng` | iproute2 | 7.3.0 | dynamic | 451 (=tc) | GPL-2.0-or-later AND MIT |
| `ss-ng` | iproute2 | 7.3.0 | dynamic | 107 (=ss) | GPL-2.0-or-later AND MIT |
| `bpftool` | bpftool | 7.8.1 | static | 1020 | GPL-2.0-only OR BSD-2-Clause |
| `bpftrace` | bpftrace | 0.27.1 | static | 83932 | Apache-2.0 AND (LGPL-2.1-only OR BSD-2-Clause) AND MIT |
| `getfacl` | acl | 2.4.0 | static | 294 | LGPL-2.1-or-later AND GPL-2.0-or-later |
| `setfacl` | acl | 2.4.0 | static | 345 | LGPL-2.1-or-later AND GPL-2.0-or-later |
| `mount.cifs` | cifs-utils | 7.9 | dynamic | 60 | GPL-3.0-or-later AND MIT |
| `iperf3` | iperf3 | 3.22.2 | dynamic | 127 | BSD-3-Clause-LBNL AND BSD-2-Clause |
| `tcpdump` | tcpdump | 4.99.7 | dynamic | 1257 | BSD-3-Clause AND BSD-2-Clause AND BSD-4-Clause AND BSD-4-Clause-UC AND BSD-4-Clause-Shortened AND ISC AND BSD-4.3RENO |
| `strace` | strace | 7.3 | static | 2148 | LGPL-2.1-or-later AND BSD-2-Clause AND ISC |
| `capsh` | libcap | 2.78 | static | 937 | BSD-3-Clause OR GPL-2.0-only |
| `getpcaps` | libcap | 2.78 | static | 893 | BSD-3-Clause OR GPL-2.0-only |
| `setpriv` | util-linux | 2.42.4 | static | 337 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `lsblk` | util-linux | 2.42.4 | static | 1142 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `blkid-ng` | util-linux | 2.42.4 | static | 849 (=blkid) | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `findmnt` | util-linux | 2.42.4 | static | 1081 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `lscpu` | util-linux | 2.42.4 | static | 781 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `curl` | curl | 8.24.0 | dynamic | 1415 | curl AND ISC |
| `dig` | bind | 9.20.32 | dynamic | 8167 | MPL-2.0 AND BSD-2-Clause AND BSD-3-Clause |
| `host` | bind | 9.20.32 | dynamic | 8135 | MPL-2.0 AND BSD-2-Clause AND BSD-3-Clause |
| `mtr` | mtr | 0.97 | dynamic | 226 | GPL-2.0-only AND BSD-3-Clause |
| `socat` | socat | 1.8.1.3 | dynamic | 4551 | GPL-2.0-only WITH OpenSSL-Exception |
| `htop` | htop | 3.5.3 | static | 1093 | GPL-2.0-or-later |
| `iostat` | sysstat | 12.8.1 | static | 359 | GPL-2.0-or-later |
| `pidstat` | sysstat | 12.8.1 | static | 407 | GPL-2.0-or-later |
| `mpstat` | sysstat | 12.8.1 | static | 345 | GPL-2.0-or-later |
| `sqlite3` | sqlite | 3.55.0 | static | 2764 | blessing |
| `rsync` | rsync | 3.5.2 | dynamic | 992 | GPL-3.0-or-later AND MIT AND PostgreSQL AND Zlib |
| `zstd` | zstd | 1.6.0 | static | 898 | (BSD-3-Clause OR GPL-2.0-only) AND MIT |
| `unzstd` | zstd | 1.6.0 | static | 898 (=zstd `-d`) | (BSD-3-Clause OR GPL-2.0-only) AND MIT |
| `zstdcat` | zstd | 1.6.0 | static | 898 (=zstd `-dcf`) | (BSD-3-Clause OR GPL-2.0-only) AND MIT |
| `xz` | xz | 5.8.5 | static | 806 | 0BSD AND GPL-2.0-or-later |
| `unxz` | xz | 5.8.5 | static | 806 (=xz `-d`) | 0BSD AND GPL-2.0-or-later |
| `xzcat` | xz | 5.8.5 | static | 806 (=xz `-dc`) | 0BSD AND GPL-2.0-or-later |
| `lz4` | lz4 | 1.11.1 | static | 451 | BSD-2-Clause AND GPL-2.0-or-later |
| `unlz4` | lz4 | 1.11.1 | static | 451 (=lz4 `-d`) | BSD-2-Clause AND GPL-2.0-or-later |
| `lz4cat` | lz4 | 1.11.1 | static | 451 (=lz4 `-dc`) | BSD-2-Clause AND GPL-2.0-or-later |
| `e2fsck-ng` | e2fsprogs | 1.47.4 | static | 887 (=e2fsck) | GPL-2.0-or-later AND LGPL-2.0-or-later AND BSD-3-Clause AND MIT AND Kazlib |
| `mke2fs-ng` | e2fsprogs | 1.47.4 | static | 715 (=mke2fs) | GPL-2.0-or-later AND LGPL-2.0-or-later AND BSD-3-Clause AND MIT AND Kazlib |
| `tune2fs-ng` | e2fsprogs | 1.47.4 | static | 707 (=tune2fs) | GPL-2.0-or-later AND LGPL-2.0-or-later AND BSD-3-Clause AND MIT AND Kazlib |
| `resize2fs-ng` | e2fsprogs | 1.47.4 | static | 563 (=resize2fs) | GPL-2.0-or-later AND LGPL-2.0-or-later AND BSD-3-Clause AND MIT AND Kazlib |
| `fsck.f2fs-ng` | f2fs-tools | 1.17.0 | static | 648 (=fsck.f2fs) | GPL-2.0-only AND (GPL-2.0-only OR LGPL-2.1-only) AND GPL-1.0-or-later AND Kazlib |
| `dump.f2fs-ng` | f2fs-tools | 1.17.0 | static | 648 (=dump.f2fs) | GPL-2.0-only AND (GPL-2.0-only OR LGPL-2.1-only) AND GPL-1.0-or-later AND Kazlib |
| `traceroute-ng` | traceroute | 2.1.6 | dynamic | 62 (=traceroute) | GPL-2.0-or-later |
| `arping-ng` | iputils | 20250605 | dynamic | 17 (=arping) | BSD-3-Clause AND GPL-2.0-or-later |
| `tracepath-ng` | iputils | 20250605 | dynamic | 13 (=tracepath) | BSD-3-Clause AND GPL-2.0-or-later |
| `tmux` | tmux | 3.8a | static | 2017 | ISC AND BSD-2-Clause AND BSD-3-Clause |
| `nano` | nano | 9.4 | static | 1330 | GPL-3.0-or-later |
| `less` | less | 710 | static | 619 | GPL-3.0-or-later OR BSD-2-Clause |
| `jq` | jq | 1.8.2 | static | 1144 | MIT |
| `bash` | bash | 5.3.20 | static | 1972 | GPL-3.0-or-later |
| `ncat` | nmap | 7.993 | dynamic | 4397 | LicenseRef-NPSL AND BSD-3-Clause WITH PCRE2-exception AND BSD-3-Clause AND MIT AND BSD-4-Clause-UC |
| `iftop` | iftop | 1.0pre4 | dynamic | 443 | GPL-2.0-or-later AND BSD-2-Clause AND BSD-4-Clause-Shortened AND BSD-4-Clause-UC |
| `tree` | tree | 2.3.2 | static | 369 | GPL-2.0-or-later |
| `pv` | pv | 1.12.7 | static | 433 | GPL-3.0-or-later |
| `wg-quick` | wireguard-tools | 1.0.20260223 | dynamic | 29 | GPL-2.0-only AND MIT |
| `awg` | amneziawg-tools | 3.1.20260812 | dynamic | 96 | GPL-2.0-only AND MIT |
| `awg-quick` | amneziawg-tools | 3.1.20260812 | dynamic | 29 | GPL-2.0-only AND MIT |
| `drill` | ldns | 1.9.2 | static | 515 | BSD-3-Clause AND ISC AND BSD-2-Clause |
| `ethtool-ng` | ethtool | 7.2 | static | 544 (=ethtool) | GPL-2.0-only |
| `nmap` | nmap | 7.993 | dynamic | 9400 | LicenseRef-NPSL AND BSD-3-Clause WITH PCRE2-exception AND BSD-3-Clause AND MIT AND BSD-4-Clause-UC |
| `nping` | nmap | 7.993 | dynamic | 5009 | LicenseRef-NPSL AND BSD-3-Clause WITH PCRE2-exception AND BSD-3-Clause AND MIT AND BSD-4-Clause-UC |
| `openssl` | openssl | 3.5.10 | dynamic | 5419 | Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause |
| `dropbear` | dropbear | 2026.95 | dynamic | 288 | MIT AND BSD-3-Clause AND BSD-2-Clause AND Unlicense AND LicenseRef-PublicDomain |
| `dbclient` | dropbear | 2026.95 | dynamic | 271 | MIT AND BSD-3-Clause AND BSD-2-Clause AND Unlicense AND LicenseRef-PublicDomain |
| `ssh` | dropbear | 2026.95 | dynamic | 271 (=dbclient) | MIT AND BSD-3-Clause AND BSD-2-Clause AND Unlicense AND LicenseRef-PublicDomain |
| `scp` | dropbear | 2026.95 | dynamic | 26 | MIT AND BSD-3-Clause AND BSD-2-Clause AND Unlicense AND LicenseRef-PublicDomain |
| `dropbearkey` | dropbear | 2026.95 | dynamic | 110 | MIT AND BSD-3-Clause AND BSD-2-Clause AND Unlicense AND LicenseRef-PublicDomain |
| `dropbearconvert` | dropbear | 2026.95 | dynamic | 105 | MIT AND BSD-3-Clause AND BSD-2-Clause AND Unlicense AND LicenseRef-PublicDomain |
| `iw` | iw | 6.17 | static | 587 | ISC |
| `gdbserver` | gdbserver | 18.1 | dynamic | 611 | GPL-3.0-or-later AND LGPL-2.1-or-later AND MIT |
| `ltrace` | ltrace | 0.8.1 | dynamic | 415 | GPL-2.0-or-later |
| `fio` | fio | 3.43 | dynamic | 1626 | GPL-2.0-only AND BSD-2-Clause |
| `eu-stack` | elfutils | 0.197 | static | 901 | (LGPL-3.0-or-later OR GPL-2.0-or-later) AND GPL-3.0-or-later AND LGPL-2.0-or-later AND LGPL-2.1-or-later |
| `eu-readelf` | elfutils | 0.197 | static | 988 | (LGPL-3.0-or-later OR GPL-2.0-or-later) AND GPL-3.0-or-later AND LGPL-2.0-or-later AND LGPL-2.1-or-later |
| `eu-nm` | elfutils | 0.197 | static | 793 | (LGPL-3.0-or-later OR GPL-2.0-or-later) AND GPL-3.0-or-later AND LGPL-2.0-or-later AND LGPL-2.1-or-later |
| `eu-unstrip` | elfutils | 0.197 | static | 901 | (LGPL-3.0-or-later OR GPL-2.0-or-later) AND GPL-3.0-or-later AND LGPL-2.0-or-later AND LGPL-2.1-or-later |
| `eu-addr2line` | elfutils | 0.197 | static | 881 | (LGPL-3.0-or-later OR GPL-2.0-or-later) AND GPL-3.0-or-later AND LGPL-2.0-or-later AND LGPL-2.1-or-later |
| `objdump` | binutils | 2.47 | static | 3064 | GPL-3.0-or-later AND LGPL-2.1-or-later AND MIPS |
| `nm` | binutils | 2.47 | static | 1602 | GPL-3.0-or-later AND LGPL-2.1-or-later AND MIPS |
| `addr2line` | binutils | 2.47 | static | 1585 | GPL-3.0-or-later AND LGPL-2.1-or-later AND MIPS |
| `readelf` | binutils | 2.47 | static | 1010 | GPL-3.0-or-later AND LGPL-2.1-or-later AND MIPS |
| `strings` | binutils | 2.47 | static | 1499 | GPL-3.0-or-later AND LGPL-2.1-or-later AND MIPS |
| `patchelf` | patchelf | 0.19.3 | static | 811 | GPL-3.0-or-later |
| `dtc` | dtc | 1.8.1 | static | 370 | GPL-2.0-or-later AND (GPL-2.0-or-later OR BSD-2-Clause) |
| `fdtdump` | dtc | 1.8.1 | static | 255 | GPL-2.0-or-later AND (GPL-2.0-or-later OR BSD-2-Clause) |
| `fdtget` | dtc | 1.8.1 | static | 260 | GPL-2.0-or-later AND (GPL-2.0-or-later OR BSD-2-Clause) |
| `fdtput` | dtc | 1.8.1 | static | 266 | GPL-2.0-or-later AND (GPL-2.0-or-later OR BSD-2-Clause) |
| `fdtoverlay` | dtc | 1.8.1 | static | 272 | GPL-2.0-or-later AND (GPL-2.0-or-later OR BSD-2-Clause) |
| `mkfs.erofs` | erofs-utils | 1.9.4 | static | 1161 | MIT AND (GPL-2.0-or-later OR MIT) |
| `fsck.erofs` | erofs-utils | 1.9.4 | static | 886 | MIT AND (GPL-2.0-or-later OR MIT) |
| `dump.erofs` | erofs-utils | 1.9.4 | static | 897 | MIT AND (GPL-2.0-or-later OR MIT) |
| `mksquashfs` | squashfs-tools | 4.7.5 | static | 1272 | GPL-2.0-or-later |
| `unsquashfs` | squashfs-tools | 4.7.5 | static | 1093 | GPL-2.0-or-later |
| `fatrace` | fatrace | 0.20.0 | static | 326 | GPL-3.0-or-later |
| `ecapture` | ecapture | 2.12.2 | static | 20459 | Apache-2.0 AND (MIT OR GPL-2.0-only) AND BSD-3-Clause AND MIT AND LicenseRef-ecapture_decryptor |
| `nsenter-ng` | util-linux | 2.42.4 | static | 318 (=nsenter) | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `unshare-ng` | util-linux | 2.42.4 | static | 330 (=unshare) | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `lsns` | util-linux | 2.42.4 | static | 1037 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `losetup` | util-linux | 2.42.4 | static | 746 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `dmesg` | util-linux | 2.42.4 | static | 386 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `wipefs` | util-linux | 2.42.4 | static | 862 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `fallocate` | util-linux | 2.42.4 | static | 262 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `zramctl` | util-linux | 2.42.4 | static | 722 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `taskset` | util-linux | 2.42.4 | static | 273 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `chrt` | util-linux | 2.42.4 | static | 272 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `ionice` | util-linux | 2.42.4 | static | 260 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `prlimit` | util-linux | 2.42.4 | static | 695 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `rfkill` | util-linux | 2.42.4 | static | 683 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `hexdump` | util-linux | 2.42.4 | static | 324 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `script` | util-linux | 2.42.4 | static | 320 | GPL-2.0-or-later AND GPL-2.0-only AND GPL-1.0-or-later AND LGPL-2.1-or-later AND BSD-4-Clause-UC AND BSD-3-Clause AND BSD-2-Clause AND ISC AND MIT AND GPL-3.0-or-later WITH Bison-exception-2.2 AND LicenseRef-PublicDomain |
| `getcap` | libcap | 2.78 | static | 917 | BSD-3-Clause OR GPL-2.0-only |
| `setcap` | libcap | 2.78 | static | 897 | BSD-3-Clause OR GPL-2.0-only |
| `pscap` | libcap-ng | 1.0 | static | 639 | LGPL-2.1-or-later AND GPL-2.0-or-later |
| `netcap` | libcap-ng | 1.0 | static | 680 | LGPL-2.1-or-later AND GPL-2.0-or-later |
| `filecap` | libcap-ng | 1.0 | static | 305 | LGPL-2.1-or-later AND GPL-2.0-or-later |
| `debugfs` | e2fsprogs | 1.47.4 | static | 811 | GPL-2.0-or-later AND LGPL-2.0-or-later AND BSD-3-Clause AND MIT AND Kazlib |
| `dumpe2fs` | e2fsprogs | 1.47.4 | static | 542 | GPL-2.0-or-later AND LGPL-2.0-or-later AND BSD-3-Clause AND MIT AND Kazlib |
| `e2image` | e2fsprogs | 1.47.4 | static | 534 | GPL-2.0-or-later AND LGPL-2.0-or-later AND BSD-3-Clause AND MIT AND Kazlib |
| `filefrag` | e2fsprogs | 1.47.4 | static | 256 | GPL-2.0-or-later AND LGPL-2.0-or-later AND BSD-3-Clause AND MIT AND Kazlib |
| `mkfs.f2fs` | f2fs-tools | 1.17.0 | static | 407 | GPL-2.0-only AND (GPL-2.0-only OR LGPL-2.1-only) AND GPL-1.0-or-later AND Kazlib |
| `resize.f2fs` | f2fs-tools | 1.17.0 | static | 648 | GPL-2.0-only AND (GPL-2.0-only OR LGPL-2.1-only) AND GPL-1.0-or-later AND Kazlib |
| `sload.f2fs` | f2fs-tools | 1.17.0 | static | 648 | GPL-2.0-only AND (GPL-2.0-only OR LGPL-2.1-only) AND GPL-1.0-or-later AND Kazlib |
| `f2fs_io` | f2fs-tools | 1.17.0 | static | 299 | GPL-2.0-only AND (GPL-2.0-only OR LGPL-2.1-only) AND GPL-1.0-or-later AND Kazlib |
| `nstat` | iproute2 | 7.3.0 | dynamic | 21 | GPL-2.0-or-later AND MIT |
| `ifstat` | iproute2 | 7.3.0 | dynamic | 37 | GPL-2.0-or-later AND MIT |
| `lnstat` | iproute2 | 7.3.0 | dynamic | 17 | GPL-2.0-or-later AND MIT |
| `genl` | iproute2 | 7.3.0 | dynamic | 27 | GPL-2.0-or-later AND MIT |
| `devlink` | iproute2 | 7.3.0 | dynamic | 166 | GPL-2.0-or-later AND MIT |
| `rtmon` | iproute2 | 7.3.0 | dynamic | 14 | GPL-2.0-or-later AND MIT |
| `nslookup` | bind | 9.20.32 | dynamic | 8137 | MPL-2.0 AND BSD-2-Clause AND BSD-3-Clause |
| `delv` | bind | 9.20.32 | dynamic | 8331 | MPL-2.0 AND BSD-2-Clause AND BSD-3-Clause |
| `nsupdate` | bind | 9.20.32 | dynamic | 8106 | MPL-2.0 AND BSD-2-Clause AND BSD-3-Clause |
| `objcopy` | binutils | 2.47 | static | 1725 | GPL-3.0-or-later AND LGPL-2.1-or-later AND MIPS |
| `strip` | binutils | 2.47 | static | 1524 | GPL-3.0-or-later AND LGPL-2.1-or-later AND MIPS |
| `size` | binutils | 2.47 | static | 1496 | GPL-3.0-or-later AND LGPL-2.1-or-later AND MIPS |
| `ar` | binutils | 2.47 | static | 1524 | GPL-3.0-or-later AND LGPL-2.1-or-later AND MIPS |
| `c++filt` | binutils | 2.47 | static | 350 | GPL-3.0-or-later AND LGPL-2.1-or-later AND MIPS |
| `elfedit` | binutils | 2.47 | static | 274 | GPL-3.0-or-later AND LGPL-2.1-or-later AND MIPS |
| `eu-strip` | elfutils | 0.197 | static | 753 | (LGPL-3.0-or-later OR GPL-2.0-or-later) AND GPL-3.0-or-later AND LGPL-2.0-or-later AND LGPL-2.1-or-later |
| `eu-elflint` | elfutils | 0.197 | static | 790 | (LGPL-3.0-or-later OR GPL-2.0-or-later) AND GPL-3.0-or-later AND LGPL-2.0-or-later AND LGPL-2.1-or-later |
| `eu-elfcmp` | elfutils | 0.197 | static | 707 | (LGPL-3.0-or-later OR GPL-2.0-or-later) AND GPL-3.0-or-later AND LGPL-2.0-or-later AND LGPL-2.1-or-later |
| `eu-size` | elfutils | 0.197 | static | 355 | (LGPL-3.0-or-later OR GPL-2.0-or-later) AND GPL-3.0-or-later AND LGPL-2.0-or-later AND LGPL-2.1-or-later |
| `eu-elfclassify` | elfutils | 0.197 | static | 402 | (LGPL-3.0-or-later OR GPL-2.0-or-later) AND GPL-3.0-or-later AND LGPL-2.0-or-later AND LGPL-2.1-or-later |
| `sqldiff` | sqlite | 3.55.0 | static | 1397 | blessing |
| `sqlite3_rsync` | sqlite | 3.55.0 | static | 1396 | blessing |
| `sar` | sysstat | 12.8.1 | static | 449 | GPL-2.0-or-later |
| `sqfstar` | squashfs-tools | 4.7.5 | static | 1272 | GPL-2.0-or-later |
| `sqfscat` | squashfs-tools | 4.7.5 | static | 1093 | GPL-2.0-or-later |
| `procan` | socat | 1.8.1.3 | dynamic | 36 | GPL-2.0-only WITH OpenSSL-Exception |
| `filan` | socat | 1.8.1.3 | dynamic | 48 | GPL-2.0-only WITH OpenSSL-Exception |
| `bashreadline` | libbpf-tools | 0.37.0 | static | 706 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `bindsnoop` | libbpf-tools | 0.37.0 | static | 731 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `biolatency` | libbpf-tools | 0.37.0 | static | 725 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `biopattern` | libbpf-tools | 0.37.0 | static | 702 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `biosnoop` | libbpf-tools | 0.37.0 | static | 730 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `biostacks` | libbpf-tools | 0.37.0 | static | 693 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `biotop` | libbpf-tools | 0.37.0 | static | 725 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `bitesize` | libbpf-tools | 0.37.0 | static | 706 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `cachestat` | libbpf-tools | 0.37.0 | static | 704 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `capable` | libbpf-tools | 0.37.0 | static | 721 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `cpudist` | libbpf-tools | 0.37.0 | static | 732 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `cpufreq` | libbpf-tools | 0.37.0 | static | 674 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `drsnoop` | libbpf-tools | 0.37.0 | static | 709 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `execsnoop` | libbpf-tools | 0.37.0 | static | 779 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `exitsnoop` | libbpf-tools | 0.37.0 | static | 732 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `filelife` | libbpf-tools | 0.37.0 | static | 748 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `filetop` | libbpf-tools | 0.37.0 | static | 729 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `fsdist` | libbpf-tools | 0.37.0 | static | 721 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `fsslower` | libbpf-tools | 0.37.0 | static | 729 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `funclatency` | libbpf-tools | 0.37.0 | static | 716 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `futexctn` | libbpf-tools | 0.37.0 | static | 714 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `gethostlatency` | libbpf-tools | 0.37.0 | static | 707 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `hardirqs` | libbpf-tools | 0.37.0 | static | 707 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `javagc` | libbpf-tools | 0.37.0 | static | 709 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `klockstat` | libbpf-tools | 0.37.0 | static | 909 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `ksnoop` | libbpf-tools | 0.37.0 | static | 705 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `llcstat` | libbpf-tools | 0.37.0 | static | 674 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `mdflush` | libbpf-tools | 0.37.0 | static | 711 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `memleak` | libbpf-tools | 0.37.0 | static | 754 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `mountsnoop` | libbpf-tools | 0.37.0 | static | 758 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `numamove` | libbpf-tools | 0.37.0 | static | 702 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `offcputime` | libbpf-tools | 0.37.0 | static | 716 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `oomkill` | libbpf-tools | 0.37.0 | static | 735 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `opensnoop` | libbpf-tools | 0.37.0 | static | 759 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `profile` | libbpf-tools | 0.37.0 | static | 690 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `readahead` | libbpf-tools | 0.37.0 | static | 681 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `runqlat` | libbpf-tools | 0.37.0 | static | 737 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `runqlen` | libbpf-tools | 0.37.0 | static | 728 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `runqslower` | libbpf-tools | 0.37.0 | static | 738 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `sigsnoop` | libbpf-tools | 0.37.0 | static | 735 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `slabratetop` | libbpf-tools | 0.37.0 | static | 707 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `softirqs` | libbpf-tools | 0.37.0 | static | 703 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `solisten` | libbpf-tools | 0.37.0 | static | 724 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `statsnoop` | libbpf-tools | 0.37.0 | static | 698 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `syncsnoop` | libbpf-tools | 0.37.0 | static | 680 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `syscount` | libbpf-tools | 0.37.0 | static | 732 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `tcpconnect` | libbpf-tools | 0.37.0 | static | 707 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `tcpconnlat` | libbpf-tools | 0.37.0 | static | 697 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `tcplife` | libbpf-tools | 0.37.0 | static | 738 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `tcppktlat` | libbpf-tools | 0.37.0 | static | 739 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `tcprtt` | libbpf-tools | 0.37.0 | static | 737 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `tcpstates` | libbpf-tools | 0.37.0 | static | 723 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `tcpsynbl` | libbpf-tools | 0.37.0 | static | 716 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `tcptop` | libbpf-tools | 0.37.0 | static | 720 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `tcptracer` | libbpf-tools | 0.37.0 | static | 755 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `vfsstat` | libbpf-tools | 0.37.0 | static | 707 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `wakeuptime` | libbpf-tools | 0.37.0 | static | 701 | (LGPL-2.1-only OR BSD-2-Clause) AND Apache-2.0 AND LGPL-2.0-or-later |
| `lldb-server` | lldb-server | 23.1.8 | static | 12731 | Apache-2.0 WITH LLVM-exception AND BSD-2-Clause AND BSD-3-Clause AND ISC AND Unicode-DFS-2015 |
| `rg` | ripgrep | 16.0.0 | dynamic | 4697 | (Unlicense OR MIT) AND BSD-3-Clause AND BSD-3-Clause WITH PCRE2-exception |
| `fd` | fd | 10.5.2 | dynamic | 2940 | MIT OR Apache-2.0 |
| `fzf` | fzf | 0.76.0 | static | 5469 | MIT AND BSD-3-Clause AND Apache-2.0 |
| `ncdu` | ncdu | 1.22 | static | 866 | MIT AND Zlib |
| `picocom` | picocom | 2024-07 | static | 333 | GPL-2.0-or-later AND BSD-2-Clause |
| `mount.nfs` | nfs-utils | 3.2.1 | dynamic | 132 | GPL-2.0-or-later AND BSD-2-Clause AND BSD-3-Clause |
| `mount.nfs4` | nfs-utils | 3.2.1 | dynamic | 132 | GPL-2.0-or-later AND BSD-2-Clause AND BSD-3-Clause |
| `umount.nfs` | nfs-utils | 3.2.1 | dynamic | 132 | GPL-2.0-or-later AND BSD-2-Clause AND BSD-3-Clause |
| `umount.nfs4` | nfs-utils | 3.2.1 | dynamic | 132 | GPL-2.0-or-later AND BSD-2-Clause AND BSD-3-Clause |
| `git` | git | 2.56.1 | dynamic | 3744 | GPL-2.0-only AND LGPL-2.1-or-later AND BSD-3-Clause AND MIT |
| `git-upload-pack` | git | 2.56.1 | dynamic | 3744 (=git `upload-pack`) | GPL-2.0-only AND LGPL-2.1-or-later AND BSD-3-Clause AND MIT |
| `git-receive-pack` | git | 2.56.1 | dynamic | 3744 (=git `receive-pack`) | GPL-2.0-only AND LGPL-2.1-or-later AND BSD-3-Clause AND MIT |
| `git-upload-archive` | git | 2.56.1 | dynamic | 3744 (=git `upload-archive`) | GPL-2.0-only AND LGPL-2.1-or-later AND BSD-3-Clause AND MIT |
| `rizin` | rizin | 0.9.1 | static | 53170 | LGPL-3.0-only AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND MIT AND NCSA AND CC0-1.0 AND ISC AND Zlib AND CC-PDDC |
| `rz-bin` | rizin | 0.9.1 | static | 53170 (=rizin `--blob-main=rz-bin`) | LGPL-3.0-only AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND MIT AND NCSA AND CC0-1.0 AND ISC AND Zlib AND CC-PDDC |
| `rz-asm` | rizin | 0.9.1 | static | 53170 (=rizin `--blob-main=rz-asm`) | LGPL-3.0-only AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND MIT AND NCSA AND CC0-1.0 AND ISC AND Zlib AND CC-PDDC |
| `rz-hash` | rizin | 0.9.1 | static | 53170 (=rizin `--blob-main=rz-hash`) | LGPL-3.0-only AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND MIT AND NCSA AND CC0-1.0 AND ISC AND Zlib AND CC-PDDC |
| `rz-diff` | rizin | 0.9.1 | static | 53170 (=rizin `--blob-main=rz-diff`) | LGPL-3.0-only AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND MIT AND NCSA AND CC0-1.0 AND ISC AND Zlib AND CC-PDDC |
| `rz-find` | rizin | 0.9.1 | static | 53170 (=rizin `--blob-main=rz-find`) | LGPL-3.0-only AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND MIT AND NCSA AND CC0-1.0 AND ISC AND Zlib AND CC-PDDC |
| `rz-gg` | rizin | 0.9.1 | static | 53170 (=rizin `--blob-main=rz-gg`) | LGPL-3.0-only AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND MIT AND NCSA AND CC0-1.0 AND ISC AND Zlib AND CC-PDDC |
| `rz-ax` | rizin | 0.9.1 | static | 53170 (=rizin `--blob-main=rz-ax`) | LGPL-3.0-only AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND MIT AND NCSA AND CC0-1.0 AND ISC AND Zlib AND CC-PDDC |
| `rz-run` | rizin | 0.9.1 | static | 53170 (=rizin `--blob-main=rz-run`) | LGPL-3.0-only AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND MIT AND NCSA AND CC0-1.0 AND ISC AND Zlib AND CC-PDDC |
| `rz-sign` | rizin | 0.9.1 | static | 53170 (=rizin `--blob-main=rz-sign`) | LGPL-3.0-only AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND MIT AND NCSA AND CC0-1.0 AND ISC AND Zlib AND CC-PDDC |
| `rz-ar` | rizin | 0.9.1 | static | 53170 (=rizin `--blob-main=rz-ar`) | LGPL-3.0-only AND GPL-2.0-only AND GPL-2.0-or-later AND GPL-3.0-or-later AND LGPL-2.1-only AND LGPL-2.1-or-later AND Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND MIT AND NCSA AND CC0-1.0 AND ISC AND Zlib AND CC-PDDC |
| `adb` | android-tools | 37.0.1 | dynamic | 5175 | Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND ISC AND MIT AND OpenSSL AND LGPL-2.1-or-later |
| `fastboot` | android-tools | 37.0.1 | dynamic | 1258 | Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND ISC AND MIT AND OpenSSL AND LGPL-2.1-or-later |
| `simg2img` | android-tools | 37.0.1 | dynamic | 67 | Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND ISC AND MIT AND OpenSSL AND LGPL-2.1-or-later |
| `img2simg` | android-tools | 37.0.1 | dynamic | 68 | Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND ISC AND MIT AND OpenSSL AND LGPL-2.1-or-later |
| `lpunpack` | android-tools | 37.0.1 | dynamic | 344 | Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND ISC AND MIT AND OpenSSL AND LGPL-2.1-or-later |
| `lpmake` | android-tools | 37.0.1 | dynamic | 389 | Apache-2.0 AND BSD-2-Clause AND BSD-3-Clause AND ISC AND MIT AND OpenSSL AND LGPL-2.1-or-later |
| `mkfs.exfat` | exfatprogs | 1.4.5 | static | 834 | GPL-2.0-or-later |
| `fsck.exfat` | exfatprogs | 1.4.5 | static | 361 | GPL-2.0-or-later |
| `tune.exfat` | exfatprogs | 1.4.5 | static | 314 | GPL-2.0-or-later |
| `exfatlabel` | exfatprogs | 1.4.5 | static | 311 | GPL-2.0-or-later |
| `dump.exfat` | exfatprogs | 1.4.5 | static | 315 | GPL-2.0-or-later |
| `mkfs.fat` | dosfstools | 4.2 | static | 338 | GPL-3.0-or-later |
| `mkfs.vfat` | dosfstools | 4.2 | static | 338 (=mkfs.fat) | GPL-3.0-or-later |
| `mkfs.msdos` | dosfstools | 4.2 | static | 338 (=mkfs.fat) | GPL-3.0-or-later |
| `fsck.fat` | dosfstools | 4.2 | static | 662 | GPL-3.0-or-later |
| `fsck.vfat` | dosfstools | 4.2 | static | 662 (=fsck.fat) | GPL-3.0-or-later |
| `fatlabel` | dosfstools | 4.2 | static | 298 | GPL-3.0-or-later |
| `zip` | zip | 3.0 | static | 483 | Info-ZIP |
| `zipcloak` | zip | 3.0 | static | 328 | Info-ZIP |
| `zipnote` | zip | 3.0 | static | 316 | Info-ZIP |
| `zipsplit` | zip | 3.0 | static | 318 | Info-ZIP |
| `unzip` | unzip | 6.0 | static | 415 | Info-ZIP |
| `funzip` | unzip | 6.0 | static | 259 | Info-ZIP |
| `zipinfo` | unzip | 6.0 | static | 415 (=unzip `-Z`) | Info-ZIP |
| `7zz` | 7zip | 26.07 | static | 2911 | LGPL-2.1-or-later AND BSD-3-Clause AND BSD-2-Clause AND LicenseRef-unRAR |
| `mosh-server` | mosh | 1.4.0 | static | 4663 | GPL-3.0-or-later |
| `mosh-client` | mosh | 1.4.0 | static | 4676 | GPL-3.0-or-later |
| `vim` | vim | 9.2.1646 | dynamic | 3691 | Vim AND LGPL-2.1-or-later AND MIT AND BSD-3-Clause AND Spencer-86 |
| `vimdiff` | vim | 9.2.1646 | dynamic | 3691 (=vim `-d`) | Vim AND LGPL-2.1-or-later AND MIT AND BSD-3-Clause AND Spencer-86 |
| `view` | vim | 9.2.1646 | dynamic | 3691 (=vim `-R`) | Vim AND LGPL-2.1-or-later AND MIT AND BSD-3-Clause AND Spencer-86 |
| `rvim` | vim | 9.2.1646 | dynamic | 3691 (=vim `-Z`) | Vim AND LGPL-2.1-or-later AND MIT AND BSD-3-Clause AND Spencer-86 |
| `rview` | vim | 9.2.1646 | dynamic | 3691 (=vim `-RZ`) | Vim AND LGPL-2.1-or-later AND MIT AND BSD-3-Clause AND Spencer-86 |
| `zsh` | zsh | 5.9.3 | static | 2294 | MIT-Modern-Variant AND GPL-2.0-only AND Spencer-86 |
| `tldr` | tealdeer | 1.9.1 | dynamic | 2712 | (MIT OR Apache-2.0) AND CC-BY-4.0 |
| `perf` | perf | 6.18.69 | static | 5790 | GPL-2.0-only AND GPL-2.0-or-later AND LGPL-2.1-only AND (LGPL-2.1-only OR BSD-2-Clause) AND (GPL-2.0-only OR BSD-2-Clause) AND GPL-2.0-only WITH Linux-syscall-note AND (Apache-2.0 OR MIT) |
| `trace-cmd` | trace-cmd | 3.4 | dynamic | 1103 | GPL-2.0-only AND LGPL-2.1-only |
| `stress-ng` | stress-ng | 0.22.03 | static | 3418 | GPL-2.0-or-later |
| `arp-scan` | arp-scan | 1.10.0 | dynamic | 330 | GPL-3.0-or-later AND BSD-3-Clause |
| `ngrep` | ngrep | 1.49.0 | dynamic | 590 | LicenseRef-ngrep |
| `nethogs` | nethogs | 0.9.0 | static | 1441 | GPL-2.0-or-later |
| `bmon` | bmon | 5.0 | static | 1007 | BSD-2-Clause AND MIT |
| `gdisk` | gptfdisk | 1.0.10 | static | 801 | GPL-2.0-only AND GPL-2.0-or-later |
| `sgdisk` | gptfdisk | 1.0.10 | static | 816 | GPL-2.0-only AND GPL-2.0-or-later |
| `cgdisk` | gptfdisk | 1.0.10 | static | 1208 | GPL-2.0-only AND GPL-2.0-or-later |
| `fixparts` | gptfdisk | 1.0.10 | static | 618 | GPL-2.0-only AND GPL-2.0-or-later |
| `age` | age | 1.4.0 | static | 4457 | BSD-3-Clause |
| `age-keygen` | age | 1.4.0 | static | 2665 | BSD-3-Clause |
| `alt-list` | (module script) | | | | MIT |

`$ALTSHARE/MANIFEST.json` (and `dist/MANIFEST-v2.json`) records per tool the recipe, upstream version, source
URL and sha256, how the checksum was verified, licence, patches, dependencies, linkage and DNS method;
`$ALTSHARE/origins.txt` has one line per tool (origin, version, linkage); `alt-list -v` and `alt-list NAME` read it.

## Build and runtime details

- Toolchain: Android NDK r30 (LTS, 30.0.16248370) from dl.google.com, verified with Google's published SHA-1
  and a pinned SHA-256, in a Debian trixie-slim image pinned by digest (packages from snapshot.debian.org). The
  image also has Go 1.27.3 (dl.google.com, pinned size and SHA-256) for eCapture, fzf and age, `bc` for eCapture's kernel
  headers, Rust 1.99.1 (static.rust-lang.org: `rustc`, `cargo` and the `aarch64-linux-android` standard library, pinned
  sizes and SHA-256) for ripgrep, fd and tealdeer, and the builder's own libelf/zlib headers for the native bpftool that
  generates the BPF skeletons of the libbpf-tools and perf.
- Target `aarch64-linux-android35`. API 35 (Android 15) is the floor, so bionic functions up to API 35 are used directly. `ndk/lib/api-site.py` generates a `CONFIG_SITE` that
  marks every bionic function introduced after API 35 as unavailable (the static `libc.a` contains them, so
  configure link tests would otherwise find them).
- Linkage rule: fully static (`-static`, NDK `libc.a`) unless the tool resolves host names. Static bionic has no
  netd client, so `getaddrinfo()` in a static binary cannot reach Android's resolver. Dynamic: nft, ipset, wg,
  bridge, ip-ng, tc-ng, ss-ng, mount.cifs, iperf3, tcpdump, curl, dig, host, mtr, socat, rsync, traceroute-ng,
  arping-ng, tracepath-ng, ncat, iftop, wg-quick, awg, awg-quick, nmap, nping, openssl, dropbear, dbclient/ssh, scp,
  dropbearkey, dropbearconvert, gdbserver, ltrace, fio, nstat, ifstat, lnstat, genl, devlink, rtmon, nslookup, delv,
  nsupdate, procan, filan, rg, fd, mount.nfs, mount.nfs4, umount.nfs, umount.nfs4, git, git-upload-pack,
  git-receive-pack, git-upload-archive, adb, fastboot, simg2img, img2simg, lpunpack, lpmake, vim, vimdiff, view, rvim,
  rview, tldr, trace-cmd, arp-scan, ngrep. Everything else is static. C++ programs (nmap, nping, gdbserver, lldb-server, nethogs, the GPT fdisk programs, the android-tools
  programs, bpftrace, patchelf, 7zz, mosh-server, mosh-client) link the NDK libc++ statically.
- DNS: no resolv.conf is read or written. Dynamic tools resolve names through bionic/netd. `drill` (ldns) talks
  to a DNS server directly; without `@server` its wrapper adds `@<first DNS server of the active default
  network>` from `$ALTSHARE/dns-servers` (`dumpsys connectivity`, `getprop net.dns1/net.dns2` fallback; never a
  public resolver). `dig` and `host` (BIND) get the same servers through `ALT_DNS_SERVERS`, which their wrapper
  exports and a small dighost.c patch uses when neither `@server` (host: the server argument) nor a resolv.conf
  names one. `nslookup`, `delv` and `nsupdate` (BIND) have the same wrapper; for `delv` and `nsupdate` BIND's
  resolv.conf reader takes `ALT_DNS_SERVERS` in place of its localhost fallback (`delv @server` and nsupdate's
  `server` command still win).
- TLS/CA: curl uses mbedTLS 3.6 LTS with the Mozilla bundle from curl.se (pinned by sha256) as
  `$ALTDIR/etc/ssl/cert.pem`; the wrapper adds `/system/etc/security/cacerts` (or the conscrypt
  apex store) when present, through `SSL_CERT_DIR`. A CA file the caller names (`--cacert`, a `cacert`
  line in `.curlrc`, `CURL_CA_BUNDLE`, `SSL_CERT_FILE`) replaces both; a directory (`--capath`, `SSL_CERT_DIR`) replaces
  only the system store, and the bundle stays trusted, as in curl itself. For an `https://`
  proxy the system store is left out with `-k` too; `--proxy-capath /system/etc/security/cacerts` adds it.
  mbedTLS loads every file of the directory, which works with Android's old-style hash names.
  BIND (dig, host, nslookup, delv, nsupdate), nmap, ncat (`--ssl`), socat (`OPENSSL:host:port`,
  `OPENSSL-LISTEN:port`) and the `openssl` CLI use OpenSSL 3.5 LTS (static) with `$ALTDIR/etc/ssl/cert.pem` as the
  default CA file (`dig +tls`, `ncat --ssl-verify`; `openssl s_client` and socat's `OPENSSL:` address verify
  against it by default) and `$ALTDIR/etc/ssl/openssl.cnf` as the default configuration (`OPENSSL_CONF` overrides
  it).
- nmap: built with NSE (nmap's bundled Lua), OpenSSL and zlib, without libssh2. Its data directory is compiled in
  as `$ALTDIR/share/nmap`, so no `--datadir` is needed. Host names resolve through netd; nmap's own reverse-DNS
  resolver uses the active network's DNS servers (`ALT_DNS_SERVERS`, exported by the wrapper as for dig/host)
  because Android has no resolv.conf. `ncat` has OpenSSL (`--ssl`, `--ssl-verify` against `$ALTDIR/etc/ssl/cert.pem`,
  HTTP Digest proxy authentication) and no Lua (`--lua-exec`).
- dropbear: nothing starts it. Host keys, the pid file and `authorized_keys` (for every user) are in `/data/local/dropbear/`; as root without `-r` the `dropbear` wrapper creates that directory (mode 700) and passes `-R`, so host keys are generated on the first connection.
  Only public-key authentication is built in (no password login: Android has no shadow/crypt); the login shell
  is `/system/bin/sh` and the session `PATH` is bionic's default (`/product/bin:...:/system/bin:...`).
  `dbclient` (also installed as `ssh`) and `scp` keep `known_hosts` and the default identity `id_dropbear` in
  `$HOME/.ssh`, or in `/data/local/dropbear` when `HOME` is unset, `/` or not writable; `scp` runs the module's
  `dbclient`. Client password and keyboard-interactive authentication read the password from the terminal.
  The server refuses agent forwarding (`ssh -A`/`dbclient -A` to the device): its socket directory would be in
  `/tmp`, which Android does not have. `dropbearkey` does not overwrite an existing key file.
- iw uses libnl 3.12 (static). gdbserver is GNU gdb 18.1's (no in-process agent). ltrace is upstream 0.8.1 with
  its aarch64 backend and the bionic linker's library list; its prototype files are in `$ALTDIR/share/ltrace`.
  fio is built without SysV shared memory (bionic has none), so it runs jobs as threads.
- strace 7.3 (static): `strace -k` (`--stack-trace`) prints the user-space stack of each system call, unwound
  with libdw and libelf of elfutils 0.197 (symbol names from the tracee's ELF symbol tables and DWARF data).
- terminfo (`$ALTDIR/share/terminfo`, used by every ncurses tool): xterm, xterm-256color, xterm-color, screen,
  screen-256color, tmux, tmux-256color, tmux-direct, screen.xterm-256color, linux, vt100, vt220, dumb, ansi, rxvt,
  alacritty, foot, kitty, ghostty, st-256color, konsole-256color, gnome-256color, putty-256color, iterm2 and
  wezterm, then the device's `/system/etc/terminfo`. kitty and Ghostty set `TERM=xterm-kitty` / `xterm-ghostty`,
  names ncurses does not have: in an ssh session from them, use `TERM=kitty` / `TERM=ghostty`.
- rsync 3.5.2: `-X` (`--xattrs`; root copies every namespace except `system.*`, so SELinux labels too, other
  users only `user.*`) and zstd and lz4 compression (`-z --compress-choice=zstd` or `lz4`, libzstd and liblz4
  static). No ACLs (`-A`; bionic has no `<sys/acl.h>`). The default remote shell is `ssh`, the module's dbclient.
- sqlite3 3.55.0: line editing, history and completion of SQL keywords, tables and columns with libedit
  20260512-3.1 (static, BSD; it reads the module's terminfo). `sqlite3 --cmdline-edit off` turns it off. History is
  kept across sessions when `SQLITE_HISTORY` names a writable file (the home directory sqlite3 finds on Android is
  `/`).
- bpftool: built without LLVM and libbfd, so there is no JIT disassembly and no skeleton features.
- bpftrace tool scripts: run them with `bpftrace /system/etc/android-linux-tools/share/bpftrace/tools/<name>.bt`.
- bpftrace: LLVM/clang 23.1.8 (BPF backend only) linked statically, plus bcc's symbol helpers, the libbpf
  commit bpftrace pins, libelf, liblzma and libpcap. Its stdlib and headers are embedded, so it needs no
  files besides the program; kprobe, tracepoint and uprobe probes need a kernel with BTF
  (`/sys/kernel/btf/vmlinux`), BPF events and tracefs. Built without libdw (no DWARF-typed uprobe arguments),
  blazesym and libbfd disassembly.
  - Kernels without `CONFIG_FUNCTION_TRACER` have no `$TRACEFS/available_filter_functions`; bpftrace then warns
    and refuses `kprobe:` probes with "No matches". Upstream's bypass for that case is `--unsafe`
    (`bpftrace --unsafe -e 'kprobe:do_sys_openat2 { @c = count(); }'`): the name is not checked against the
    list, wildcards do not expand, and the kernel still rejects blacklisted functions. `--unsafe` also allows
    `system()` and other destructive builtins, so the wrapper does not add it.
  - Without `CONFIG_FTRACE_SYSCALLS` there is no `tracepoint:syscalls:*`; `tracepoint:raw_syscalls:sys_enter`
    and `sys_exit` (the syscall number is `args.id`) still work.
- eCapture 2.12.2 (`ecapture`): as upstream's Android release, the BPF objects of the Android modules (`tls` for
  OpenSSL/BoringSSL, `gotls`, `bash`) twice: CO-RE (used when the kernel has BTF) and non-CO-RE, compiled against
  arm64 kernel headers (used otherwise; `--btf=1`/`--btf=2` force one set); Go and cgo with the NDK clang, libpcap from the libpcap recipe,
  linked fully static. It needs root.
- ELF tools: GNU binutils 2.47 `objdump`, `nm`, `addr2line`, `readelf`, `strings` (aarch64 ELF target); elfutils
  0.197 `eu-stack`, `eu-readelf`, `eu-nm`, `eu-unstrip`, `eu-addr2line` (zlib only: no zstd-compressed sections or
  bzip2/xz-compressed files; no debuginfod, no C++ demangling); patchelf 0.19.3. On devices that ship `readelf`, `strings`, `nm` and so on,
  the installer renames the binutils wrappers to `<name>-ng`.
- Filesystem images: erofs-utils 1.9.4 (`mkfs.erofs`, `fsck.erofs`, `dump.erofs`; lz4/lz4hc, lzma, deflate, zstd;
  single-threaded, no FUSE) and squashfs-tools 4.7.5 (`mksquashfs`, `unsquashfs`; gzip, xz, lz4, zstd), with the
  zstd, xz and lz4 libraries of those recipes and the NDK zlib. Appending to an existing image writes a recovery
  file to `$HOME` first, so where `HOME` is not writable (root's is often `/`) pass `-recovery-path DIR`. bionic has
  no thread cancellation: when an append is interrupted twice or fails, the restore of the original image can hang;
  `mksquashfs dummy IMAGE -recover RECOVERY-FILE` restores it from the recovery file. dtc 1.8.1 with `fdtdump`, `fdtget`, `fdtput`,
  `fdtoverlay` (no YAML output). fatrace 0.20.0 reports file access events system-wide (fanotify, root).
- exFAT and FAT: exfatprogs 1.4.5 (`mkfs.exfat`, `fsck.exfat`, `tune.exfat`, `exfatlabel`, `dump.exfat`; mkfs.exfat
  looks for an existing filesystem or partition table with util-linux's libblkid) and dosfstools 4.2 (`mkfs.fat`,
  `fsck.fat`, `fatlabel`, and `mkfs.vfat`, `mkfs.msdos`, `fsck.vfat` as the same programs under their legacy
  names; FAT names and labels use dosfstools' built-in CP850 table). Devices that ship `mkfs.exfat` or
  `fsck.exfat` get `mkfs.exfat-ng`/`fsck.exfat-ng` from the installer.
- Info-ZIP: Zip 3.0 (`zip`, `zipcloak`, `zipnote`, `zipsplit`) and UnZip 6.0 (`unzip`, `funzip`, and `zipinfo`, which
  is `unzip -Z`), both with Debian's patch series (security and build fixes; see `ndk/REFERENCES.md`), Zip64,
  UTF-8 file names and traditional PKWARE encryption; stored and deflated entries (no bzip2). Devices that ship
  `unzip` or `zipinfo` get `unzip-ng`/`zipinfo-ng` from the installer.
- 7-Zip 26.07 (`7zz`): upstream's standalone console program with every format built in (7z, xz, zip, tar, RAR
  extraction, ...), compiled with upstream's clang/arm64 makefile and its arm64 assembler code, static. The RAR
  decoder is under the unRAR licence restriction (`LicenseRef-unRAR`, `DOC/unRarLicense.txt`). `7zz -w` without
  a path would use `/tmp`, which Android lacks (7-Zip then uses the current directory).
- mosh 1.4.0: `mosh-server` and `mosh-client` (protobuf 3.21.12, ncurses and OpenSSL's AES-OCB, static). Upstream's
  `mosh` command is a Perl script and the module has no Perl, so it is not shipped. The usual use is the phone as the
  server: on a computer with mosh installed, `mosh root@<phone>` logs in through the module's dropbear SSH server
  (see dropbear above) and starts `mosh-server` there; mosh-server listens on a UDP port in 60001-60999 by default.
  To use the phone as the client, start `mosh-server new` on the remote host (for example over `ssh`), then run
  `MOSH_KEY=<key> mosh-client <IP> <port>` with the key and port of its `MOSH CONNECT <port> <key>` line; mosh-client
  takes a numeric IP address. bionic's locale is UTF-8, which mosh-server requires.
- Vim 9.2.1646 (`vim`; `vimdiff`, `view`, `rvim` and `rview` are vim with `-d`, `-R`, `-Z`, `-RZ`): huge feature set,
  terminal only (no GUI, no X, no Perl/Python/Lua/Ruby/Tcl interfaces, no NetBeans), ncursesw with the module's
  terminfo. `$VIM` and `$VIMRUNTIME` default to `$ALTDIR/share/vim` (upstream's runtime files, help included).
  The module's system vimrc (`$VIM/vimrc`) adds a last place for swap files after Vim's `.,~/tmp,/var/tmp,/tmp`
  (Android has no `/tmp` or `/var/tmp`): the caller's `$TMPDIR`, for root `/data/local/android-linux-tools/tmp`.
  Root's temporary files go there too instead of to `/data/local/tmp`.
  Dynamic: `ch_open()` resolves host names through netd.
- zsh 5.9.3 (static): modules linked into the program (no module loading at run time), all of zsh's modules except
  `zsh/net/tcp` and `zsh/zftp` (host name lookups), `zsh/newuser` (the first-start setup menu), `zsh/example` and those
  needing gdbm, PCRE or libcap. `fpath` defaults to the function library in `$ALTDIR/share/zsh/functions`. Temporary
  files (here-documents, `=(...)`) go to `$TMPDIR` (patch; zsh's default would be `/tmp`), root's
  and those of root's bash to `/data/local/android-linux-tools/tmp` instead of `/data/local/tmp`.
  `/system/bin/sh` stays the default shell; start zsh with `zsh` (for example `ssh -t phone zsh`).
- tealdeer 1.9.1 (`tldr`): the English pages of tldr-pages (commit `1d22cad`, pinned at build time) are shipped in
  `$ALTDIR/share/tldr`, so `tldr tar` works offline with no first download. `tldr --update` downloads the current
  pages (HTTPS with rustls and its bundled Mozilla roots) into the user cache, `$XDG_CACHE_HOME/tealdeer` or
  `$HOME/.cache/tealdeer`; once that cache has pages, tldr uses it, otherwise the shipped pages (patch). When
  neither `XDG_CACHE_HOME` nor `TEALDEER_CACHE_DIR` is set and `HOME` is not writable (root's and the adb shell's
  `HOME` is often `/`), the wrapper sets `XDG_CACHE_HOME` to `/data/local/android-linux-tools/cache` for root
  (created 0700; left unset if that fails) and to `$TMPDIR/.cache` for other users. No pages are downloaded
  unless `--update` is given or auto-update is turned on in tealdeer's config file.
- perf 6.18.69 (`perf`, from the longterm kernel's `tools/perf`, static): libelf and libdw (elfutils; DWARF line and
  variable info, `perf probe`, `--call-graph dwarf`), libtraceevent 1.9.1 (`perf trace`, `perf sched`, `perf kmem`,
  `perf lock`), the kernel tree's libbpf with the BPF skeletons (`perf stat --bpf-counters`, `perf record --off-cpu`,
  `perf lock contention -b`, ...), the arm64 PMU event tables, zstd (`perf record -z`), xz and C++ demangling. No
  python or perl scripting, no TUI (reports print to the terminal), no libunwind, libnuma, libpfm4, babeltrace2,
  capstone, libLLVM or libbfd; `perf script --dlfilter` and libtraceevent plugins cannot be loaded by a static
  program. Temporary files go to `/data/local/tmp`; when perf runs as root, those it opens again by name (the vDSO
  copy, decompressed kernel modules, the kcore extract) go to the root-only `/data/local/android-linux-tools/tmp`
  (`/data/local/tmp` if that cannot be used). perf needs root (or a lowered
  `/proc/sys/kernel/perf_event_paranoid`) for system-wide and kernel profiling; when `HOME` is not writable the
  build-id cache (`$HOME/.debug`, or `$PERF_BUILDID_DIR`) is skipped (`perf record --no-buildid-cache` skips it
  always).
  Annotation (`perf annotate`, and in `perf report`/`perf top`) runs `objdump` and source-line lookups
  (`--sort srcline`, `perf annotate -l`) run `addr2line`, both found through `PATH`: the module's GNU binutils
  `objdump` and `addr2line`. Where the installer renamed them to `objdump-ng` and `addr2line-ng` because the device
  ships its own (`alt-list -r` shows it), `PATH` finds the device's programs; pass `--objdump=objdump-ng` (annotate,
  report, top) and `--addr2line=addr2line-ng` (annotate, report, script).
- trace-cmd 3.4 (`trace-cmd`, dynamic): the ftrace front end (`record`, `report`, `start`/`stop`/`show`, `stat`,
  `list`, `profile`, `stream`, `listen`, `agent`, ...) with libtracefs 1.8.4, libtraceevent and zstd linked in and
  the system `libz.so`; trace files are compressed with zstd by default. It needs root and tracefs. Decompressed
  data of compressed trace files goes to `/data/local/tmp`; `record --daemonize` and `listen -D` run without their
  `/var/run` pid file (Android has no `/var`). No libtraceevent plugins are shipped; trace-cmd looks for them in
  `$TRACEEVENT_PLUGIN_DIR` and `$HOME/.local/lib/traceevent/plugins` (`trace-cmd report -N` loads none). No
  libaudit (`trace-cmd profile` prints system call numbers) and no python bindings.
- stress-ng 0.22.03 (`stress-ng`, static): upstream's static build. 73 stressors are built as stubs:
  `stress-ng --<name> 1` skips them with "stressor will be skipped, it is not implemented on this system" and the
  reason they were built without. stress-ng's probes for librt and pthread support fail on bionic (no `pthread_cancel()`, POSIX
  AIO or message queues); the reason of 30 stubs names librt or pthread support: `bad-ioctl`, `clock`, `close`,
  `dev`, `epoll`, `epollmany`, `exit-group`, `fd-race`, `flipflop`, `hrtimers`, `hugepage`, `inode-flags`,
  `loadavg`, `mcontend`, `membarrier`, `memthrash`, `mq`, `mtx`, `mutex`, `nanosleep`, `prio-inv`, `procfs`,
  `pthread`, `sem`, `shm`, `sleep`, `sleepstorm`, `sysfs`, `timer`, `vma`. The other 43 stubs: `acct`, `acl`, `aio`,
  `aiol`, `apparmor`, `context`, `crypt`, `dfp`, `dynlib`, `eigen`, `eventfd`, `factor`, `fanotify`, `gpu`,
  `handle`, `inotify`, `ioport`, `ipsec-mb`, `jpeg`, `judy`, `key`, `lockbus`, `mincore`, `mmaprandom`, `mpfr`,
  `mremap`, `ovpn`, `pkey`, `plugin`, `prime`, `rdrand`, `readahead`, `regs`, `remap`, `rseq`, `sctp`, `sendfile`,
  `smi`, `stackmmap`, `tlb-numa`, `tsc`, `x86cpuid`, `x86syscall`. Temporary files and the UNIX domain sockets of
  the socket stressors (`sockfd`, and `sock`/`udp`/`dccp` with `--sock-domain unix` and so on) go to `--temp-path`
  (default: the current directory; a socket path longer than 107 bytes stops the stressor), so run it from a
  writable directory such as `/data/local/tmp` or pass `--temp-path`.
  `stress-ng` is the upstream name, not an `-ng` rename by the installer.
- util-linux 2.42.4 also provides `nsenter-ng`, `unshare-ng`, `lsns`, `losetup`, `dmesg`, `wipefs`, `fallocate`,
  `zramctl`, `taskset`, `chrt`, `ionice`, `prlimit`, `rfkill`, `hexdump` and `script`; libcap `getcap`/`setcap`;
  libcap-ng `pscap`, `netcap`, `filecap`; e2fsprogs `debugfs`, `dumpe2fs`, `e2image`, `filefrag`; f2fs-tools
  `mkfs.f2fs`, `resize.f2fs`, `sload.f2fs` (no SELinux labelling), `f2fs_io`; iproute2 `nstat`, `ifstat`
  (history files: `NSTAT_HISTORY`/`IFSTAT_HISTORY`, set by the wrappers when unset, see `ndk/REFERENCES.md`), `lnstat`,
  `genl`, `devlink`, `rtmon`; binutils `objcopy`, `strip`, `size`, `ar`, `c++filt`, `elfedit`; elfutils `eu-strip`,
  `eu-elflint`, `eu-elfcmp`, `eu-size`, `eu-elfclassify`; sqlite `sqldiff` and `sqlite3_rsync`; sysstat `sar` (its
  collector `sadc` is in `$ALTDIR/libexec`; daily files default to `/data/local/var/log/sa`, which sadc does not create: make it once with
  `mkdir -p /data/local/var/log/sa`); squashfs-tools
  `sqfstar`, `sqfscat`; socat `procan`, `filan`. Names that a device already has (`dmesg`, `losetup`, `hexdump`,
  `taskset`, `strip`, ...) are renamed to `<name>-ng` by the installer; `nsenter-ng` and `unshare-ng` always carry
  the suffix.
- bcc libbpf-tools 0.37.0: the 57 CO-RE tools of upstream's `libbpf-tools/` (`execsnoop`, `opensnoop`, `tcpconnect`,
  `biolatency`, `runqlat`, `offcputime`, `profile`, ...), each a static program with its BPF object embedded. They
  need root and a kernel with BTF (`/sys/kernel/btf/vmlinux`). Upstream's alias names are not installed: use
  `fsdist -t ext4` / `fsslower -t f2fs` (and so on) and `sigsnoop -k`.
- lldb-server: from LLVM 23.1.8 (the release bpftrace's LLVM is built from), static, for remote debugging with
  lldb (`lldb-server platform --listen '*:5039' --server` or `lldb-server gdbserver :5039 -- program`).
- rizin 0.9.1: upstream's Android configuration, one static program with the bundled capstone, tree-sitter and
  compression libraries; `rz-bin`, `rz-asm`, `rz-hash`, `rz-diff`, `rz-find`, `rz-gg`, `rz-ax`, `rz-run`, `rz-sign`
  and `rz-ar` are commands that start it as that program. Data files are in `$ALTDIR/share/rizin`.
- android-tools 37.0.1: `adb`, `fastboot`, `simg2img`, `img2simg`, `lpunpack`, `lpmake` from the AOSP sources in
  the nmeum/android-tools CMake packaging, with its bundled libusb (usbfs, no udev), fmt and BoringSSL, and
  protobuf 3.21.12, brotli, PCRE2, lz4 and zstd from this tree. `adb` keeps its key pair in `$HOME/.android`. When
  `HOME` is unset or not writable, the wrapper sets `HOME=/data/local/android-linux-tools` (created 0700) for root
  and `HOME=/data/local/tmp` for other users; if root cannot create or use that directory (it must be a directory
  owned by root, not a symlink), the wrapper stops with a message. No mDNS discovery.
- git 2.56.1: with the https/http transport (libcurl with mbedTLS, CA file `$ALTDIR/etc/ssl/cert.pem`); ssh
  remotes use the `ssh` command in `PATH` (the module's dbclient). No Perl, Python or Tcl/Tk parts (`git add -p`
  is built in; no `git svn`, `git send-email`, gitk) and no WebDAV push. `git submodule`, `git mergetool`,
  `git request-pull`, `git filter-branch` and `git quiltimport` are shell scripts in `$ALTDIR/share/git-core`,
  started through aliases in `$ALTDIR/etc/gitconfig` with the module's bash. Pager `less`, default editor `nano`
  (`GIT_EDITOR`/`core.editor` override it). `git-upload-pack`, `git-receive-pack` and `git-upload-archive` are
  commands for serving a repository over ssh.
- ripgrep 16.0.0 (`rg`) and fd 10.5.2: built with cargo from their `Cargo.lock`; fd uses the system allocator
  (no bundled jemalloc). ripgrep has the PCRE2 engine (`rg -P`/`--pcre2`: look-around, backreferences; PCRE2 10.46
  bundled by the pcre2-sys crate, without JIT on this target). fzf 0.76.0 (Go, static; root's
  temporary files go to `/data/local/android-linux-tools/tmp` instead of `/data/local/tmp`). ncdu 1.22
  (the C line) with the module's terminfo. picocom 2024-07 (serial terminal; custom baud rates, flock locking).
- mount.nfs (nfs-utils 3.2.1, libtirpc 1.3.8): the NFS mount helper under its four upstream names (`mount.nfs`,
  `mount.nfs4`, `umount.nfs`, `umount.nfs4`), for kernels with the NFS client. NFSv4: `mount.nfs4 server:/export
  /mnt/point -o vers=4.2`. No GSS/Kerberos, no idmapd, no statd (NFSv3 mounts need `-o nolock`).
- WireGuard/AmneziaWG: `wg`, `awg` and the upstream Android `wg-quick`/`awg-quick` (`src/wg-quick/android.c`, a
  C program: no bash needed; it drives the stock `ip`, `iptables`, `ndc` and the netd DnsResolver over binder).
  awg-quick is patched to use the kernel `amneziawg` link type when the kernel has it, before falling back to
  userspace amneziawg-go, as upstream linux.bash does.
- arp-scan 1.10.0 (`arp-scan`, dynamic: target host names resolve through netd, `--numeric` skips that): ARP host
  discovery on a local network (`arp-scan --localnet -I <interface>`), with libpcap and libcap (arp-scan keeps only
  `CAP_NET_RAW` and enables it only while it opens the capture). Vendor names come from the IEEE OUI list
  (`ieee-oui.txt`) and `mac-vendor.txt` of the release, shipped in `$ALTDIR/share/arp-scan` and compiled in as the
  default of `--ouifile` and `--macfile`. `get-oui` (which downloads a current list from the IEEE) and
  `arp-fingerprint` (Perl) are not shipped. It needs root (or `CAP_NET_RAW`).
- ngrep 1.49.0 (`ngrep`, dynamic: host names in the BPF filter resolve through netd): grep for packet payloads,
  with libpcap, PCRE2 for the match expression (the pcre2 recipe has no JIT) and IPv6. Run as root, it drops to
  the user `nobody` after opening the capture, as upstream does (`-R` keeps root). No Docker container names (`-r`)
  and no `tcpkill` (`-K`).
- nethogs 0.9.0 (`nethogs`, static, C++): network bandwidth per process, from libpcap captures matched to sockets
  through `/proc/net/tcp*`/`udp*` and `/proc/<pid>/fd`; ncurses. It needs root.
- bmon 5.0 (`bmon`, static): bandwidth monitor and rate estimator per interface, with the netlink input (libnl
  3.12 route statistics), curses and ASCII output, and libconfuse 3.4 for its configuration file (`/etc/bmon.conf`,
  then `~/.bmonrc`).
- GPT fdisk 1.0.10 (static, C++): `gdisk` (interactive), `sgdisk` (command line; popt 1.19), `cgdisk` (curses;
  ncursesw) and `fixparts` (MBR repair), with util-linux's libuuid for new GUIDs. Devices that ship `sgdisk` (AOSP
  builds it in `external/gptfdisk`) get `sgdisk-ng` from the installer.
- age 1.4.0 (`age`, `age-keygen`; Go, static): file encryption with X25519, passphrase (scrypt), SSH and
  post-quantum hybrid (`age-keygen -pq`) recipients. `age-inspect` and the `age-plugin-batchpass` plugin are not
  shipped; plugin recipients run `age-plugin-<name>` from `PATH`.
- Per-tool sources surveyed, patches and the reasons for each recipe's approach: `ndk/REFERENCES.md`.

## Building

```
./build-ndk.sh                 # build the image, all recipes, stage + check + zip the module into dist/
./build-ndk.sh --clean         # same after deleting .work/ndk/{build,out,stage} and the v2 files in dist/ (downloads kept)
./build-ndk.sh --clean-all     # like --clean and also delete the downloaded sources (.work/ndk/dl)
./build-ndk.sh curl strace     # only these recipes (and their dependencies), no packaging
./build-ndk.sh --image-only    # only build the container image
./build-ndk.sh --shell         # open a shell in the builder container
JOBS=16 MEM=12G ./build-ndk.sh  # make -j and memory limit (defaults)
```

- The host needs only docker (no `--privileged`; the container runs as the calling user with all capabilities
  dropped and `/src` read-only) and systemd. The run is wrapped in `systemd-run --user --scope
  -p MemoryMax=$MEM -p MemorySwapMax=0`, and the same limit is passed as `docker run --memory/--memory-swap`,
  which is what actually bounds the compilers. Network access is needed for the image and the source downloads
  (including the Go modules of eCapture, fzf and age, kept in `.work/ndk/dl/go-mod`, and the Rust crates of ripgrep,
  fd and tealdeer, kept in `.work/ndk/dl/cargo-home`; a rebuild with those caches runs offline).
- Everything else (NDK, autotools, meson, python, zip) is inside the image. Scratch space is `.work/ndk/`
  (`dl/` sources, `build/` trees and logs, `out/` binaries, `stage/`). Output: `dist/android-linux-tools-<ver>.zip`,
  its `.sha256` file, `dist/MANIFEST-v2.json` and `dist/phone-test.sh`.
- Files: `build-ndk.sh` (host entry point), `ndk/Dockerfile` (builder image), `ndk/build.sh` (driver),
  `ndk/lib/env.sh` (cross environment), `ndk/lib/api-site.py` (`CONFIG_SITE` for the API level), `ndk/build.conf` (`V2_VERSION`, `MODULE_RELEASE`, `SOURCE_DATE_EPOCH`),
  `ndk/recipes.list` (build order), `ndk/recipes/<name>.sh`, `ndk/patches/<name>/*.patch`, `ndk/tools.tsv`
  (wrapper name, recipe, program, fixed arguments, DNS flag; in module order), `ndk/module/` (`customize.sh`,
  `uninstall.sh`, `alt-list`, `dns-servers`, `openssl.cnf`, `git/gitconfig`, `vim/vimrc`, `META-INF/`), `ndk/package.sh` and `ndk/scripts/` (`stage.py`, `check.py`,
  `manifest.py`, `layout_test.py`, `common.py`; host only: `upstream-check.py`, `deps.py`), `phone-test.sh` (self-check
  script).
- Recipes: `VERSION`, `URL`, `SHA256`, `CHECKSUM_SOURCE` (signature key fingerprint or the published checksum
  the sha256 was verified against when pinning), `LICENSE`, `DEPS`, optional `LINKAGE=dynamic`, `EXTRA_SRCS`
  (e.g. bash's official patch series), optional `TARBALL`/`SRCDIR` (download name, source directory) and a `build()`
  function. Runtime data of a program (nmap's,
  ltrace's, bpftrace's tool scripts, git's templates and scripts, rizin's data files, vim's runtime files, zsh's function
  library, tealdeer's tldr pages, perf's report tips and syscall groups, libtirpc's netconfig for mount.nfs, arp-scan's OUI list and vendor file) goes to `/work/out/data/rt/<recipe>/<path under $ALTDIR>` and is merged into the runtime tree. Each recipe builds against a private sysroot
  with only its declared dependencies and is cached by a hash of recipe, patches, the files it copies from
  `ndk/module/<recipe>/` (git's `gitconfig`, vim's `vimrc`), environment (`ndk/lib/env.sh`, `ndk/lib/api-site.py`), the
  driver `ndk/build.sh`, `SOURCE_DATE_EPOCH`, builder image (`ndk/Dockerfile`) and dependency hashes.
  A failed recipe stops the build before packaging. All recipes share `.work/ndk/dl/`: the build stops before any
  download if two recipes name different files (different SHA256) the same.
- Patches are applied in order; each starts with a header saying why and citing its source (upstream commits,
  termux-packages, buildroot, Debian, or written for this module).
- Reproducible: two `./build-ndk.sh --clean` runs give byte-identical binaries, ZIP and MANIFEST
  (`SOURCE_DATE_EPOCH`, `-ffile-prefix-map`, sorted ZIP entries, fixed mtimes, `zip -X -D` in TZ=UTC; for `ecapture`,
  go-bindata's `-modtime` records `SOURCE_DATE_EPOCH` instead of the build-time mtimes of the embedded BPF objects).
- Pin check (host, python3 only; not used by the build): `python3 -I ndk/scripts/upstream-check.py [RECIPE...]`
  prints `recipe pinned newest status` for every recipe (or the named ones), comparing each recipe's `VERSION` with
  the newest release that [Repology](https://repology.org) lists for the project, one request per second. Status
  `current`, `outdated`, `newer-line` (the newest release is on a later release line than the one the recipe
  follows on purpose: bind, mbedtls, ncdu, openssl, perf, protobuf), `ahead`, `unknown` (no stable release or no
  Repology project) or `error`; exit status 1 when a recipe is outdated, else 2 when a lookup failed, else 0.
- Rebuild set (host, python3 only; not used by the build): `python3 -I ndk/scripts/deps.py rdeps NAME...` prints
  the named recipes and every recipe that depends on one of them, directly or not (for example `rdeps mbedtls`:
  mbedtls, curl, git), the recipes a change of them rebuilds; `deps NAME...` prints what they depend on. One recipe
  per line, in build order.

## Releases

- Releases are published on Forgejo (<https://git.digtvbg.com/ivangotoy/android-linux-tools/releases>) with
  the ZIP and its `.sha256` file as assets (one ZIP from v2.3-r1; releases up to v2.2-r2 have both flavour ZIPs);
  the read-only GitHub mirror carries a copy of each release from v2.3-r2 on (same tag, text and assets;
  <https://github.com/ivangotoy/android-linux-tools/releases>). The tag of a
  published release is never moved; a fix gets a new `-rN`.
- Verifying a download: the release text ends with the ZIP's SHA-256 (`SHA-256 of <zip>: <hash>`, from v2.9-r7 on).
  With the ZIP and its `.sha256` in one directory, `sha256sum -c android-linux-tools-<version>.zip.sha256` must print
  `OK`; `sha256sum android-linux-tools-<version>.zip` must also print the hash shown in the release text.
- Release pipeline: bump `V2_VERSION`/`MODULE_RELEASE` in `ndk/build.conf`, add the `- vX.Y-rN: ...` bullet under
  History and on top of `CHANGELOG.md`, push, then run Actions -> module-release. `ci/module-release.sh` (runner `release-host`) builds with
  `./build-ndk.sh` on a persistent build cache, checks the ZIP, writes the release commit (Contents/size lines,
  every command's libexec size from the built ZIP, `update.json`) and the annotated tag, pushes the tag, creates a draft release with the ZIP and `.sha256` (both
  downloaded back and compared), publishes it and pushes main last, so `update.json` on main names a version only
  once its release is published; when a push lands on main while the release is being published, the script merges
  that main into the release commit and pushes again (at most three pushes; a conflict stops it with the step to do
  by hand). A failure before publishing never moves main; it deletes the draft and then the
  tag, so the same version can run again, unless the forge may hold a release for the tag (a draft request or
  publish whose reply was lost): then both are kept and named for a check by hand. It stops early if the tag exists.
  Last, `ci/github-copy.sh` waits until the push mirror has delivered the tag to GitHub and copies the release there
  (a draft with both assets, then published, the ZIP downloaded back and compared); a failed copy fails the job with
  the command for a retry by hand and leaves the Forgejo release and main as they are.
- Module updates: module.prop carries `updateJson=https://git.digtvbg.com/ivangotoy/android-linux-tools/raw/branch/main/update.json`.
  `ndk/package.sh` writes `dist/update.json` for the built ZIP; the release commit copies it to `update.json`
  at the repo root, so the root file always names the newest published release. Its `changelog` link is
  `CHANGELOG.md` (newest release first) at the release tag.
- Git refs reach GitHub through the Forgejo push mirror (branches and tags); the GitHub releases are copies of the
  Forgejo ones. Module updates come from Forgejo only (`updateJson`).

## History

- v1 (`v3.24-r1`, versionCode 32401): unmodified Alpine Linux aarch64 (musl) packages with a bundled musl
  loader and a resolv.conf overlay. Its builder was removed after v2.2-r1 (see git history).
- v2.0: NDK builds, hybrid with Alpine binaries for unported tools.
- v2.1: every tool is an NDK build; no musl runtime, no resolv.conf overlay.
- v2.2: runtime files under `/system/etc/android-linux-tools`, so the tools work for non-root users.
- v2.2-r2: same programs as v2.2-r1; adds the MIT `LICENSE` and drops the dead Alpine build code.
- v2.3-r1: adds bpftrace 0.27.1; the builder image gains `g++` and `xxd`; one ZIP instead of the lite/full
  flavours.
- v2.3-r2: same programs as v2.3-r1; removes device details from docs and shipped files; the installer no
  longer handles the old prototype module.
- v2.4-r1: adds nmap and nping (with NSE), the openssl CLI, dropbear (dropbear, dbclient/ssh, scp, dropbearkey,
  dropbearconvert), iw (with libnl), gdbserver, ltrace and fio.
- v2.5-r1: adds eCapture, the elfutils programs eu-stack, eu-readelf, eu-nm, eu-unstrip and eu-addr2line, GNU
  binutils objdump, nm, addr2line, readelf and strings, patchelf, dtc (with fdtdump, fdtget, fdtput, fdtoverlay),
  erofs-utils, squashfs-tools, fatrace and bpftrace's tool scripts; the builder image gains Go and `bc`.
- v2.6-r1: adds the bcc libbpf-tools, lldb-server, rizin, android-tools (adb, fastboot, simg2img, img2simg,
  lpunpack, lpmake), git, ripgrep, fd, fzf, ncdu, picocom and mount.nfs, and more programs of sources already
  built: util-linux (nsenter-ng, unshare-ng, lsns, losetup, dmesg, wipefs, fallocate, zramctl, taskset, chrt,
  ionice, prlimit, rfkill, hexdump, script), libcap (getcap, setcap), libcap-ng (pscap, netcap, filecap), e2fsprogs
  (debugfs, dumpe2fs, e2image, filefrag), f2fs-tools (mkfs.f2fs, resize.f2fs, sload.f2fs, f2fs_io), iproute2 (nstat,
  ifstat, lnstat, genl, devlink, rtmon), BIND (nslookup, delv, nsupdate), binutils (objcopy, strip, size, ar,
  c++filt, elfedit), elfutils (eu-strip, eu-elflint, eu-elfcmp, eu-size, eu-elfclassify), sqlite (sqldiff,
  sqlite3_rsync), sysstat (sar), squashfs-tools (sqfstar, sqfscat) and socat (procan, filan); the builder image
  gains Rust and the builder's libelf/zlib headers.
- v2.6-r2: same programs as v2.6-r1; the build fails when a recipe cannot be fetched or patched and rebuilds
  every recipe when the builder image changes, ripgrep and fd ship the Rust standard library licence, tmux puts
  its socket directory in the caller's `TMPDIR`, `alt-list -r` exits 0, and the dead resolv.conf handling is
  gone from the installer and self-check.
- v2.6-r3: same programs as v2.6-r2; ships the licence texts of the NDK sysroot (bionic) and of the Mozilla CA
  bundle (MPL-2.0), and the self-check removes the tmux socket directory from the caller's `TMPDIR`.
- v2.6-r4: same programs as v2.6-r3; the installer stops when an `-ng` rename fails and its fallback `abort`
  removes the module directory, adb run by root keeps its key pair in `/data/local/android-linux-tools`
  instead of `/data/local/tmp` (the old pair is not copied), `mkfs.erofs`, `iperf3` and `eu-readelf` run by root without a `TMPDIR` use
  the root-only `/data/local/android-linux-tools/tmp`, and the self-check makes root's work directory there,
  cleans up when it is interrupted or its output is gone, and removes the tmux socket only from a directory of
  its own; the build checks each download before it gets its name in `dl/` and removes the ZIP when a check
  after zipping fails.
- v2.6-r5: same versions as v2.6-r4; `uninstall.sh` removes `/data/local/android-linux-tools` when the module is
  removed (not on upgrade), the `nstat` and `ifstat` wrappers set a history file when none is set (root: in the
  root-only directory), `pv -c` uses its shared lock file only if it is a private regular file, `ncat -U --udp`
  without `--source` autobinds an abstract source socket instead of a name in `TMPDIR`, and `ecapture` embeds its
  BPF objects with a fixed modification time.
- v2.7-r1: adds Info-ZIP Zip 3.0 and UnZip 6.0 (`zip`, `zipcloak`, `zipnote`, `zipsplit`, `unzip`, `funzip`,
  `zipinfo`), 7-Zip 26.06 (`7zz`), Vim 9.2.1355 (`vim`, `vimdiff`, `view`, `rvim`, `rview`), zsh 5.9.2,
  tealdeer 1.9.1 (`tldr`, with the English tldr-pages for offline use), mosh 1.4.0 (`mosh-server`,
  `mosh-client`), exfatprogs 1.4.4 and dosfstools 4.2; every other program is the same as in v2.6-r5.
- v2.7-r2: same programs as v2.7-r1; module.prop carries `updateJson`, so the root manager app offers
  module updates from the Forgejo releases.
- v2.7-r3: same programs as v2.7-r2; built and released by the Forgejo pipeline.
- v2.7-r4: same programs as v2.7-r3; the module's system vimrc gives Vim a writable last place for swap files (the
  caller's `TMPDIR`, for root the root-only `/data/local/android-linux-tools/tmp`), the self-check has version
  checks for most of the commands added in v2.4, v2.5 and v2.7, and the licence files add the texts of rizin's bundled capstone-next,
  libdemangle, libmspack, zydis and Zycore, and a note that eCapture's Go module elibpcap declares no licence.
- v2.8-r1: adds perf 6.18.65 (with libtraceevent 1.9.1 and libdw), trace-cmd 3.4 (with libtracefs 1.8.4) and
  stress-ng 0.22.02, and the self-check has version checks for them; the other programs are built from the same
  sources as in v2.7-r4.
- v2.8-r2: same tools as v2.8-r1, with fixes: stress-ng's socket stressors (`sockfd`, and `sock`, `udp` and `dccp`
  with the unix domain) make their UNIX domain sockets in `--temp-path` instead of `/tmp`, which Android does not
  have; the bcc libbpf-tools and bpftrace keep the vDSO copy they use to name `[vdso]` frames of user stacks in
  memory instead of `/tmp`; `dropbear` and `dropbearkey` make key files as upstream does, so `dropbearkey` no
  longer replaces an existing key file; the licence data
  of pv (GPL-3.0-or-later), f2fs-tools, libcap-ng and util-linux names the licences of their sources and the module
  ships util-linux's licence texts; `NOTICE.txt` names git's gitconfig and vim's vimrc among the module's own files;
  the notes of the squashfs-tools and iproute2 patches and comments in `dns-servers` and the self-check are
  reworded.
- v2.9-r1: adds arp-scan 1.10.0, ngrep 1.49.0, nethogs 0.9.0, bmon 5.0, gdisk/sgdisk/cgdisk/fixparts (gptfdisk 1.0.10) and age 1.3.2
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
- v2.9-r3: same programs as v2.9-r2; liburcu's licence data adds LicenseRef-Boehm-GC and the module ships its
  text and the header notices of the linked `uatomic` headers, and tcpdump's `LICENSE.source-notices` adds the
  notice of `print-rx.c`; the header notices of files that no shipped program links are dropped: rizin's
  `sdb/src/diff.c` and zstd `threading.h`, util-linux's `libuuid/src/parse.c`, dropbear's `progressmeter.c`,
  `fake-rfc2553.c`, `svr-authpam.c`, `gcm.c` and `cli-readconf.c`, zsh's `openssh_bsd_setres_id.c` and
  e2fsprogs' `lib/et/com_right.c`.
- v2.9-r4: same programs as v2.9-r3; perf run as root makes the temporary files it opens again by name (the vDSO
  copy, decompressed kernel modules, the kcore extract) in the module's root-only
  `/data/local/android-linux-tools/tmp` instead of `/data/local/tmp`, where the shell user could swap them; the
  module ships musl's `COPYRIGHT` for the musl-derived code of mount.cifs and util-linux and the header notices of
  nmap's `nbase/nbase_misc.c` and of ldns' `rbtree.c`, `rbtree.h`, `radix.h` and `duration.h`; the licence fields
  add MIT (cifs-utils), BSD-2-Clause (ldns), Zlib (rsync, ncdu, rizin) and CC-PDDC (rizin); the note of iftop patch
  0004 names the right thread (packet capture, not the resolver).
- v2.9-r5: same programs as v2.9-r4, all rebuilt; the builder (`ndk/build.sh`) retries a download whose
  connection the server resets, stops a recipe when its patches cannot be copied next to its licence, clears a
  recipe's runtime data before it is built again, and builds a failed dependency once, listing the recipes that
  need it as failed without building them; the builder image's downloads (`ndk/Dockerfile`) and the release
  workflow's reads retry a reset connection as well.
- v2.9-r6: same programs as v2.9-r5, all rebuilt (a recipe's build is now also keyed by the names of its patches,
  so a renamed patch rebuilds it); the installer (`customize.sh`) puts mv's own error into its message when the
  rename of a wrapper to `<name>-ng` fails, and stops the install when it cannot write the rename map that
  `alt-list` reads; README and `ndk/REFERENCES.md` corrections (Contents licence cells, the Dynamic list, what
  removal keeps, sar's data directory, make targets and licence notes).
- v2.9-r7: same programs as v2.9-r6; the installer (`customize.sh`) stops on a device whose root manager reports
  an architecture other than arm64 or an API level below 35; `alt-list NAME...` looks a tool up by its name or its
  installed name, `alt-list -v` lists versions and linkage, `alt-list -h` prints the help; the release text carries
  the ZIP's SHA-256; the builder container uses docker's bridge network instead of the host's; tests of `check.py`,
  `layout_test.py`, `alt-list` and `dns-servers`.
- v2.9-r8: curl 8.24.0 (CVE-2026-111954: use after free when a transfer follows a failed redirect) with mbedTLS
  3.6.8 (CVE-2026-115490: a TLS 1.3 handshake could complete without secret keys), so curl and git's https
  transport are rebuilt; the curl build no longer passes `--without-librtmp`, an option curl removed in 8.20.0;
  the copy of a release to the GitHub mirror reads every page of GitHub's release list.
- v2.9-r9: OpenSSL 3.5.10 (13 Low-severity CVEs, among them CVE-2026-107493: a use-after-free in
  PEM_X509_INFO_read_bio_ex), so BIND, nmap and mosh are rebuilt; zstd 1.6.0 (CVE-2026-124851: streaming
  decompression of crafted data could expose an internal buffer), so perf, erofs-utils, squashfs-tools,
  android-tools and trace-cmd are rebuilt; perf 6.18.67 (`perf record` wrote past a bitmap for a CPU mask naming
  CPU `nbits`); sgdisk's popt carries the upstream fix of the `--help` printing overflows (CVE-2026-18839); the
  update notice's changelog link opens the new `CHANGELOG.md` (newest release first).
- v2.9-r10: same programs as v2.9-r9, all rebuilt: `ndk/lib/api-site.py`, which every recipe's build depends on,
  now also skips a `#define` continued onto the next line when it lists the bionic functions after API 35 (the NDK r30
  headers have none, so the configure results are unchanged); the release script matches the README History bullet
  with the tag's dots taken literally and stops unless CHANGELOG.md starts with the release's bullet; a README
  Troubleshooting section, and the README names `ndk/build.sh` and `ndk/lib/api-site.py` in the recipe cache key;
  host-only `ndk/scripts/upstream-check.py` (recipe pins against the newest upstream release; ncdu follows its 1.x
  line) and `ndk/scripts/deps.py` (the recipes a change rebuilds); tests of `api-site.py`, `manifest.py` and the curl,
  drill, dig/nmap, dropbear and tldr wrappers, and of the busybox ash containers on alpine:latest.
- v2.9-r11: same programs as v2.9-r10, all rebuilt: `ndk/build.sh`, which every recipe's build depends on, names
  all nine licence file patterns it looks for in its "NO LICENCE FILE" message; the `ndk/tools.tsv` note on the
  `dnsenv` flag names nslookup, delv and nsupdate too; the README Files list names `ndk/lib/api-site.py` and the
  host-only `ndk/scripts/upstream-check.py` and `ndk/scripts/deps.py`, its OpenSSL note names all five BIND
  programs, and its list of C++ programs adds bpftrace, patchelf, 7zz, mosh-server and mosh-client;
  `ndk/REFERENCES.md` names every recipe that uses ncurses, OpenSSL, libelf, liblzma, libcap, libzstd, liblz4 and
  libuuid; tests of the vimrc's full-path swap file names, of a release whose `.sha256` file does not match the
  ZIP, and of the licence message.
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
- v2.9-r13: same programs as v2.9-r12, all rebuilt (`ndk/lib/env.sh` and `ndk/build.sh`, which every recipe's build
  depends on, gain `install_link`): the multi-call programs `fsck.f2fs`, `mksquashfs`, `unsquashfs`, `mount.nfs` and
  `git-remote-http` are in the ZIP once, and the installer (`customize.sh`) makes their nine other names (`dump.f2fs`,
  `resize.f2fs`, `sload.f2fs`, `sqfstar`, `sqfscat`, `mount.nfs4`, `umount.nfs`, `umount.nfs4`, `git-remote-https`)
  hardlinks of them in `libexec` from the new `etc/alt-links`, stopping the install with `ln`'s error when a link
  fails; REFERENCES names libedit among the recipes whose upstream publishes no checksum.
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

## Licences

The repository's own code (build scripts, recipes, staging and check scripts, and the module's own scripts:
the wrappers, `alt-list`, `customize.sh`, `uninstall.sh`, `dns-servers`, `openssl.cnf`, git's `gitconfig`, vim's `vimrc` and `phone-test.sh`) is MIT licensed, see `LICENSE`
(Copyright (c) 2026 Ivan Angelov). The ZIP ships it as `share/licenses/android-linux-tools/LICENSE`.

The bundled third-party tools keep their upstream licences. Their SPDX identifiers are listed in
`share/licenses/NOTICE.txt` inside the module and in `MANIFEST.json`; the licence files each package ships
are in `share/licenses/ndk/<package>/`, next to the patches applied to it. The notices of the Android NDK's C
library (bionic, linked into every program) and sysroot headers are in `share/licenses/ndk/android-ndk-sysroot/NOTICE`. The patches in `ndk/patches/` (and
those copies) keep the terms of their upstream authors. The source of every bundled tool is the upstream
tarball named, with its sha256, in its recipe and in `MANIFEST.json`, plus the patches in `ndk/patches/`.

## More KernelSU modules

Check out my other great KernelSU modules here: https://git.digtvbg.com/explore/repos?q=kernelsu-module&topic=1
