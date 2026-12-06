;;; $DOOMDIR/cli.el -*- lexical-binding: t; -*-
;; Loaded by the `doom' CLI only (sync, env, doctor), never by Emacs itself.

;; Keep per-process / per-session vars out of the envvar file: `doom sync' run
;; from an agent session (Claude Code etc.) or a systemd unit would otherwise
;; persist them, and the daemon would hand stale values to every subprocess.
;; Hyprland/Wayland vars come fresh from the systemd user env instead.
(with-eval-after-load 'doom-cli
  (dolist (re '("^CLAUDE" "^AI_AGENT$" "^OMARCHY_AGENT_" "^TMPDIR$"
                "^INVOCATION_ID$" "^JOURNAL_STREAM$" "^MANAGERPID" "^SYSTEMD_EXEC_PID$"
                "^MEMORY_PRESSURE_" "^HYPRLAND_INSTANCE_SIGNATURE$" "^KITTY_LISTEN_ON$"
                "^STARSHIP_SESSION_KEY$" "^MOTD_SHOWN$" "^_$"))
    (add-to-list 'doom-env-deny re t)))
