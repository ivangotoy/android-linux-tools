VERSION=3.8a
URL=https://github.com/tmux/tmux/releases/download/$VERSION/tmux-$VERSION.tar.gz
SHA256=fabf29af2d69e2760f3d07aed912f281907290a25ec4459e31e4b8cff154d0c9
CHECKSUM_SOURCE="no upstream checksum or signature; sha256 equals the GitHub release asset digest"
LICENSE="ISC AND BSD-2-Clause AND BSD-3-Clause"
DEPS="libevent ncurses"
build() {
  # licence notices that exist only in the headers of compiled files (REFERENCES.md), into LICENSE.source-notices
  alt_source_notices LICENSE.source-notices alerts.c arguments.c attributes.c cfg.c client.c cmd-attach-session.c \
    cmd-bind-key.c cmd-break-pane.c cmd-capture-pane.c cmd-choose-tree.c cmd-command-prompt.c cmd-confirm-before.c \
    cmd-copy-mode.c cmd-detach-client.c cmd-display-menu.c cmd-display-message.c cmd-find-window.c cmd-find.c \
    cmd-if-shell.c cmd-join-pane.c cmd-kill-pane.c cmd-kill-server.c cmd-kill-session.c cmd-kill-window.c \
    cmd-list-buffers.c cmd-list-clients.c cmd-list-commands.c cmd-list-keys.c cmd-list-panes.c cmd-list-sessions.c \
    cmd-list-windows.c cmd-load-buffer.c cmd-lock-server.c cmd-move-window.c cmd-new-session.c cmd-new-window.c \
    cmd-paste-buffer.c cmd-pipe-pane.c cmd-queue.c cmd-refresh-client.c cmd-rename-session.c cmd-rename-window.c \
    cmd-resize-pane.c cmd-resize-window.c cmd-respawn-pane.c cmd-respawn-window.c cmd-rotate-window.c \
    cmd-run-shell.c cmd-save-buffer.c cmd-select-layout.c cmd-select-pane.c cmd-select-window.c cmd-send-keys.c \
    cmd-server-access.c cmd-set-buffer.c cmd-set-environment.c cmd-set-option.c cmd-show-environment.c \
    cmd-show-messages.c cmd-show-options.c cmd-show-prompt-history.c cmd-source-file.c cmd-split-window.c \
    cmd-swap-pane.c cmd-swap-window.c cmd-switch-client.c cmd-unbind-key.c cmd-wait-for.c cmd.c colour.c compat.h \
    compat/bitstring.h compat/closefrom.c compat/fdforkpty.c compat/freezero.c compat/getopt_long.c \
    compat/getpeereid.c compat/imsg-buffer.c compat/imsg.c compat/imsg.h compat/queue.h compat/reallocarray.c \
    compat/recallocarray.c compat/setproctitle.c compat/strtonum.c compat/tree.h compat/unvis.c compat/vis.c \
    compat/vis.h control-notify.c control.c environ.c events-payload.c events.c file.c format-draw.c format.c \
    fuzzy.c grid-reader.c grid-view.c grid.c hooks.c hyperlinks.c input-keys.c input.c job.c json.c key-bindings.c \
    key-string.c layout-custom.c layout-set.c layout.c log.c menu.c mode-tree.c monitor.c names.c options-table.c \
    options.c osdep-linux.c paste.c popup.c proc.c prompt-history.c prompt.c regsub.c resize.c screen-redraw.c \
    screen-write.c screen.c server-acl.c server-client.c server-fn.c server.c session.c sort.c spawn.c status.c \
    style.c tmux-protocol.h tmux.c tmux.h tty-acs.c tty-draw.c tty-features.c tty-keys.c tty-term.c tty.c \
    utf8-combined.c utf8.c window-border.c window-buffer.c window-client.c window-clock.c window-copy.c \
    window-customize.c window-panes.c window-switch.c window-tree.c window-visible.c window.c
  # Android has no /tmp: default socket/temp dir (the wrapper also sets TMUX_TMPDIR)
  export CPPFLAGS="$CPPFLAGS -D_PATH_TMP=\\\"/data/local/tmp/\\\""
  # the "working reallocarray" probe is a run test, so a cross build always adds compat/reallocarray.c,
  # which clashes with bionic's reallocarray in a static link: give tmux's copy its own name
  export CPPFLAGS="$CPPFLAGS -Dreallocarray=tmux_reallocarray"
  configure_std --disable-utf8proc --enable-static
  make -j"$JOBS"
  install_bin tmux tmux
}
