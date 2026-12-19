# zsh: the shell with its modules linked in (no dynamic module loading) and its function library in
# $ALTDIR/share/zsh (compiled-in fpath). /system/bin/sh stays the default shell for everything.
VERSION=5.9.3
URL=https://www.zsh.org/pub/zsh-$VERSION.tar.xz
SHA256=460a07591097aab196da8befad6941e9495bd8412d1470e2fc3fac6b74d40c26
# the GPL-2.0 text for the three GPL completion functions (zsh has no copy): SPDX license-list-data, tag v3.29.0 =
# commit 31ba1a50e5397e00a304dbadc76531740e89ee48 (as cacert's MPL-2.0), fetched by commit so the bytes cannot change
SPDX_COMMIT=31ba1a50e5397e00a304dbadc76531740e89ee48
EXTRA_SRCS=("https://raw.githubusercontent.com/spdx/license-list-data/$SPDX_COMMIT/text/GPL-2.0-only.txt aaf135472f81c5b4a0dca9367e5bb5e9750032b5bebe5442b36e4c0a47430df3")
CHECKSUM_SOURCE="detached signature $URL.asc, Oliver Kiddle key 9F4EC7A0A204BF615341F1560EE22DA76A334BEAC2C2BBF3E883D5EC4E9C91F4 (zsh.org/pub/zsh-keyring.asc); GPL-2.0-only.txt: no upstream checksum, SPDX license-list-data tag v3.29.0 (commit $SPDX_COMMIT), sha256 recorded at pin time"
# the shell and its core functions: zsh's LICENCE (MIT-Modern-Variant); some completion functions are GPL:
# Linux/Command/_qdbus, openSUSE/Command/_zypper and _osc (GPLv2). Completion/Unix/Command/_darcs (GPL-2.0-or-later)
# is not in the 5.9.3 tarball (made with tar --exclude-vcs, which drops every entry named _darcs)
LICENSE="MIT-Modern-Variant AND GPL-2.0-only AND Spencer-86"
DEPS="ncurses"
build() {
  local alt=/system/etc/android-linux-tools m
  # LICENSE*: collected into the licence directory by build.sh
  install -m 0644 "$DL/GPL-2.0-only.txt" LICENSE.GPL-2.0.txt
  # the notices of linked files with their own authors (zsh-style terms with another copyright holder, the BSD code
  # in compat.c, Henry Spencer's in pattern.c): only in their headers. openssh_bsd_setres_id.c compiles to an empty
  # object on bionic (setresuid/setresgid exist): not listed
  alt_source_notices LICENSE.source-notices Src/compat.c Src/pattern.c \
    Src/Zle/textobjects.c Src/Modules/attr.c Src/Modules/curses.c Src/Modules/datetime.c Src/Modules/langinfo.c \
    Src/Modules/mapfile.c Src/Modules/nearcolor.c Src/Modules/param_private.c Src/Modules/regex.c \
    Src/Modules/terminfo.c
  # configure's run tests cannot run in a cross build and would take their pessimistic answers (no 64-bit integer
  # type, no named FIFOs, ...): the answers for aarch64 bionic. rlim_t: Termux packages/zsh's values.
  configure_std --disable-dynamic --enable-multibyte --with-term-lib=ncursesw --disable-gdbm --disable-pcre \
    --disable-cap --enable-function-subdirs --enable-site-fndir=no \
    --enable-fndir="$alt/share/zsh/functions" --enable-scriptdir="$alt/share/zsh/scripts" \
    zsh_cv_long_is_64_bit=yes zsh_cv_printf_has_lld=yes zsh_cv_func_realpath_accepts_null=yes \
    zsh_cv_func_tgetent_accepts_null=yes zsh_cv_func_tgetent_zero_success=no zsh_cv_rlim_t_is_longer=no \
    zsh_cv_type_rlim_t_is_unsigned=yes zsh_cv_getcwd_malloc=yes zsh_cv_sys_fifo=yes zsh_cv_sys_lseek=yes \
    zsh_cv_sys_link=yes zsh_cv_sys_path_dev_fd=/proc/self/fd ac_cv_have_dev_ptmx=yes
  grep -q '^#define ZSH_64_BIT_TYPE\|^#define LONG_IS_64_BIT' config.h
  grep -q '^#define HAVE_FIFOS 1' config.h
  # every module that is not linked in by default, except: zsh/net/tcp and zsh/zftp (they resolve host names,
  # which a static program cannot do through netd), zsh/newuser (the setup menu for users without startup
  # files), zsh/example; zsh/db/gdbm, zsh/pcre and zsh/cap need libraries that are not built (disabled above)
  for m in $(sed -n 's/^name=\([^ ]*\) .*link=no .*/\1/p' config.modules); do
    case "$m" in
      zsh/net/tcp|zsh/zftp|zsh/newuser|zsh/example|zsh/db/gdbm|zsh/pcre|zsh/cap) ;;
      *) sed -i "s|^name=$m \(.*\)link=no |name=$m \1link=static |" config.modules ;;
    esac
  done
  make -j"$JOBS"
  install_bin Src/zsh zsh
  # function library and scripts as "make install" puts them (functions of the modules linked in only)
  local d="$B/destdir/$NAME"
  rm -rf "$d"
  make DESTDIR="$d" install.fns
  rm -rf "$OUT/data/rt/zsh"
  mkdir -p "$OUT/data/rt/zsh/share"
  cp -a "$d$alt/share/zsh" "$OUT/data/rt/zsh/share/zsh"
  [ -z "$(find "$OUT/data/rt/zsh" ! -type f ! -type d)" ]
}
