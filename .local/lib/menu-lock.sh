# shellcheck shell=bash
# menu-lock.sh - one instance per menu script; running it again closes the menu.
#
#   source "$HOME/.local/lib/menu-lock.sh"
#   menu_lock NAME [tofi|omarchy]   # already running: close its menu and exit 0
#   selection=$(... | tofi-dmenu ...)
#   menu_unlock                     # before starting anything long-lived
#
# The lock is a flock(1) on $XDG_RUNTIME_DIR/NAME.lock. The kernel drops it when
# the holder exits or dies, so there is no stale PID file and no check-then-write
# race. Child processes inherit the descriptor, though, and a long-lived one
# (wl-copy's clipboard daemon, a terminal, a background download) would keep the
# lock after the script is gone: call menu_unlock before starting one, or close
# the descriptor on that command with {MENU_LOCK_FD}>&-.
#
# Closing: tofi gets MENU_LOCK=NAME in its environment, so only this script's
# tofi is killed, not every tofi on screen. The Omarchy shell menu is a single
# shared one and is closed with `omarchy-menu close`.

menu_lock() {
  local name=$1 kind=${2:-tofi} pid
  exec {MENU_LOCK_FD}>>"${XDG_RUNTIME_DIR:-/tmp}/${name}.lock"
  if flock -n "$MENU_LOCK_FD"; then
    export MENU_LOCK="$name"
    return 0
  fi

  case "$kind" in
    omarchy) omarchy-menu close ;;
    tofi)
      for pid in $(pgrep -x tofi); do
        grep -qxzF "MENU_LOCK=$name" "/proc/$pid/environ" 2>/dev/null && kill "$pid"
      done
      ;;
  esac
  exit 0
}

menu_unlock() {
  [[ -n ${MENU_LOCK_FD:-} ]] || return 0
  exec {MENU_LOCK_FD}>&-
  unset MENU_LOCK_FD MENU_LOCK
}
