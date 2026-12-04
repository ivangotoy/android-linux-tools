# zsh: the shell with its modules linked in (no dynamic module loading) and its function library in
# $ALTDIR/share/zsh (compiled-in fpath). /system/bin/sh stays the default shell for everything.
VERSION=5.9.2
URL=https://www.zsh.org/pub/zsh-$VERSION.tar.xz
SHA256=36fa734374b44783582cec09bcd67822e2f992c779ec1624ab5596df078d2f81
# the GPL-2.0 text for the four GPL completion functions (zsh has no copy): SPDX license-list-data, tag v3.29.0 =
# commit 31ba1a50e5397e00a304dbadc76531740e89ee48 (as cacert's MPL-2.0), fetched by commit so the bytes cannot change
SPDX_COMMIT=31ba1a50e5397e00a304dbadc76531740e89ee48
EXTRA_SRCS=("https://raw.githubusercontent.com/spdx/license-list-data/$SPDX_COMMIT/text/GPL-2.0-only.txt aaf135472f81c5b4a0dca9367e5bb5e9750032b5bebe5442b36e4c0a47430df3")
CHECKSUM_SOURCE="detached signature $URL.asc, dana key 7CA7ECAAF06216B90F894146ACF8146CAE8CBBC4; GPL-2.0-only.txt: no upstream checksum, SPDX license-list-data tag v3.29.0 (commit $SPDX_COMMIT), sha256 recorded at pin time"
# the shell and its core functions: zsh's LICENCE (MIT-Modern-Variant); some completion functions are GPL:
# Completion/Unix/Command/_darcs (2.0 or later), Linux/Command/_qdbus, openSUSE/Command/_zypper and _osc (GPLv2)
LICENSE="MIT-Modern-Variant AND GPL-2.0-or-later AND GPL-2.0-only AND Spencer-86"
DEPS="ncurses"
build() {
  local alt=/system/etc/android-linux-tools m
  # LICENSE*: collected into the licence directory by build.sh
  install -m 0644 "$DL/GPL-2.0-only.txt" LICENSE.GPL-2.0.txt
  # the notices of linked files with their own authors (zsh-style terms with another copyright holder, the BSD code
  # in compat.c and openssh_bsd_setres_id.c, Henry Spencer's in pattern.c): only in their headers
  alt_source_notices LICENSE.source-notices Src/compat.c Src/pattern.c Src/openssh_bsd_setres_id.c \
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
# alt_source_notices OUT FILE...: the copyright and permission notices (comment blocks with "Copyright" and
# "Redistribution" or "permission") of linked source files whose licence is only in their headers, each under a
# "== FILE" line, into OUT; a listed file without such a block stops the build (a source bump moved the notice)
alt_source_notices() {
  local out=$1 f n
  shift
  : > "$out"
  for f in "$@"; do
    n=$(LC_ALL=C awk '/\/\*/{b=""; c=1} c{b=b $0 "\n"} /\*\//{if (c && b ~ /Copyright/ && tolower(b) ~ /redistribution|permission/) printf "%s", b; c=0}' "$f")
    if [ -z "$n" ]; then
      echo "no copyright and permission notice in $f" >&2
      exit 1
    fi
    printf '== %s\n%s\n\n' "$f" "$n" >> "$out"
  done
}
