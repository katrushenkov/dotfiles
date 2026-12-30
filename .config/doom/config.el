;;; $DOOMDIR/config.el -*- lexical-binding: t; -*-
;; Rationale for the non-obvious bits below lives in
;; ~/.local/src/datagrip/sc/doom/WHY.md.

(load! "private.el" "~/.local/src/datagrip/private/configs/" t)

(setq which-key-idle-delay 0.0
      which-key-idle-secondary-delay 0.0)

(setq-default default-directory "~/.local/src/datagrip/")
;; The dashboard buffer exists before this file loads, so `setq-default'
;; above doesn't reach it; pin its cwd directly.
(setq +dashboard-pwd-policy "~/.local/src/datagrip/")

;; No banner (nil fn also drops the graphical logo) and no GitHub footer.
(setq +dashboard-ascii-banner-fn nil)
(setq +dashboard-functions (remove '+dashboard-widget-footer +dashboard-functions))

(setq display-line-numbers-type t)

;; Frame padding matching Omarchy's window gaps.
(add-to-list 'default-frame-alist '(internal-border-width . 8))

(setq-default delete-by-moving-to-trash t)  ; dired deletes go to the freedesktop trash
(setq scroll-margin 3
      evil-want-fine-undo t)

(setq org-directory "~/.local/src/datagrip/")

;; Give headings stable links that survive moving or renaming them.
(setq org-id-link-to-org-use-id 'create-if-interactive
      org-id-locations-file (expand-file-name ".orgids" org-directory))

(use-package! org-contacts
  :after org
  :custom (org-contacts-files '("~/.local/src/datagrip/contacts.org"))
  :config
  ;; "@Name" completion checks `major-mode' literally; journal isn't listed.
  (add-to-list 'org-contacts-completion-enabled-mode-list 'org-journal-mode)

  (defun +org-contacts-invalidate-anniversaries-h ()
    "Invalidate cached anniversaries when a contacts file changes."
    (when (and buffer-file-name
               (seq-some (lambda (file)
                           (file-equal-p buffer-file-name (expand-file-name file)))
                         org-contacts-files))
      (setq org-contacts-last-update nil)
      (when (boundp 'org--diary-sexp-entry-cache)
        (maphash (lambda (key _value)
                   (when (string-match-p "\\`(org-contacts-anniversaries\\_>" (car key))
                     (remhash key org--diary-sexp-entry-cache)))
                 org--diary-sexp-entry-cache))))

  (add-hook 'after-save-hook #'+org-contacts-invalidate-anniversaries-h)
  (add-hook 'after-revert-hook #'+org-contacts-invalidate-anniversaries-h))

;; Scanned non-recursively (top-level *.org only); journal files have no
;; .org extension, so the journal dir would add nothing.
(setq org-agenda-files (list org-directory))

;; Refile into the current file or any agenda file, showing the file in the
;; completion path and allowing new parent headings after confirmation.
(setq org-refile-targets
      '((nil :maxlevel . 3)
        (org-agenda-files :maxlevel . 3))
      org-refile-use-outline-path 'file
      org-outline-path-complete-in-steps nil
      org-refile-allow-creating-parent-nodes 'confirm)

;; Save the destination before removing the subtree from the source on disk.
;; If either buffer had unsaved edits, leave the move pending in both.
(defadvice! +org-refile-save-a (fn &rest args)
  :around #'org-refile
  (let ((source (or (buffer-base-buffer) (current-buffer)))
        (modified-before (seq-filter #'buffer-modified-p (buffer-list)))
        target)
    (let ((org-after-refile-insert-hook
           (cons (lambda ()
                   (setq target (or (buffer-base-buffer) (current-buffer))))
                 org-after-refile-insert-hook)))
      (prog1 (apply fn args)
        (when (buffer-live-p target)
          (if (or (memq source modified-before) (memq target modified-before))
              (message "Refiled in memory. Save the destination before the source.")
            (with-current-buffer target
              (when (and buffer-file-name (buffer-modified-p))
                (save-buffer)))
            (when (and (not (buffer-modified-p target))
                       (buffer-live-p source))
              (with-current-buffer source
                (when (and buffer-file-name (buffer-modified-p))
                  (save-buffer))))))))))

;; One date-tree archive; .archive/ is outside the non-recursive agenda scan.
(setq org-archive-location (concat org-directory ".archive/archive.org::datetree/"))

;; "datetree/" archives go under year/month, without the day level.
(defadvice! +org-archive-month-tree-a (fn &rest args)
  :around #'org-archive-subtree
  (let* ((month-p nil)
         (find-month (lambda (d &optional keep)
                       (setq month-p t)
                       (org-datetree-find-month-create d keep)))
         (paste (symbol-function 'org-paste-subtree)))
    (require 'org-datetree)
    (cl-letf (((symbol-function 'org-datetree-find-date-create) find-month)
              ((symbol-function 'org-paste-subtree)
               (lambda (&optional level &rest rest)
                 (apply paste (if (and month-p (natnump level)) (1- level) level)
                        rest))))
      (apply fn args))))

;;; Capture templates
;; `setf'+`alist-get' replaces entries in place (`add-to-list' would leave
;; stale duplicates after editing). `%a' and `%u'/`%U' prefixes are dropped
;; from Doom's defaults on purpose.

;; Real name is machine-local: private.el may `defvar' it first.
(defvar my/work-org-file "work.org"
  "Top-level org file for the \"w\" capture template.")

(after! org
  (dolist (tpl
           `(("w" "Work" entry
              (file+headline ,my/work-org-file "Inbox")
              "* TODO %? :work:\n%i" :prepend t)
             ("b" "Book" entry
              (file "books.org")
              "* %^{Название}\n%^{AUTHOR}p%^{YEAR}p"
              :immediate-finish t)
             ;; Timed SCHEDULED → appt desktop notification.
             ("r" "Reminder" entry
              (file "reminders.org")
              "* TODO %^{Напоминание}\nSCHEDULED: %^T"
              :immediate-finish t :after-finalize +org-refresh-appt-after-capture-h)
             ("n" "Personal notes" entry
              (file+headline +org-capture-notes-file "Inbox")
              "* %?\n%i" :prepend t)
             ("pn" "Project-local notes" entry
              (file+headline +org-capture-project-notes-file "Inbox")
              "* %?\n%i" :prepend t)
             ("on" "Project notes" entry
              (function +org-capture-central-project-notes-file)
              "* %?\n %i" :heading "Notes" :prepend t)
             ("t" "Personal todo" entry
              (file+headline +org-capture-todo-file "Inbox")
              "* TODO %?\n%i" :prepend t)
             ("pt" "Project-local todo" entry
              (file+headline +org-capture-project-todo-file "Inbox")
              "* TODO %?\n%i" :prepend t)
             ("pc" "Project-local changelog" entry
              (file+headline +org-capture-project-changelog-file "Unreleased")
              "* %U %?\n%i" :prepend t)
             ("ot" "Project todo" entry
              (function +org-capture-central-project-todo-file)
              "* TODO %?\n %i" :heading "Tasks" :prepend nil)
             ("oc" "Project changelog" entry
              (function +org-capture-central-project-changelog-file)
              "* %U %?\n %i" :heading "Changelog" :prepend t)
             ;; Routed through org-journal so captures land in the monthly files.
             ("j" "Journal entry" plain (function +org-journal-capture-location)
              "** %?\n%i")))
    (setf (alist-get (car tpl) org-capture-templates nil nil #'equal)
          (cdr tpl))))

;; `:w'/`:wq'/`:x' finalize a capture instead of just saving the buffer.
(add-hook 'org-capture-mode-hook
          (defun +org-capture-evil-w-finalizes-h ()
            (setq-local evil-ex-commands (copy-alist evil-ex-commands))
            (dolist (cmd '("w[rite]" "wq" "x[it]"))
              (evil-ex-define-cmd cmd #'org-capture-finalize))))

;; Popup module can swallow which-key's close during capture; force it.
(add-hook 'org-capture-mode-hook #'which-key--hide-popup-ignore-command)

;;; Org look & behaviour

;; Plain-text timestamps: org-modern's 0.8-height badge misaligns tables.
(after! org-modern
  (setq org-modern-timestamp nil)
  (when (eq system-type 'darwin)
    (setq org-modern-star '("●" "○" "✸" "✿" "◆" "▶"))))

;; Timestamps without the weekday: <2026-11-05>, <2026-11-05 14:00>.
(after! org
  (setq org-timestamp-formats '("%Y-%m-%d" . "%Y-%m-%d %H:%M")))

;; personal/work are mutually exclusive.
(setq org-tag-alist
      '((:startgroup)
        ("personal" . ?p)
        ("work" . ?w)
        (:endgroup)
        ("call" . ?c)
        ("read" . ?r)
        ("crypt" . ?x)))

;; Doom's popup hack undersizes the tag window on first use with Org 9.8.
(after! org
  (advice-remove #'org-fast-tag-selection #'+popup--org-fix-popup-window-shrinking-a))

;; :crypt: encrypts the body only — the heading title stays plaintext.
(after! org-crypt
  (setq org-crypt-key user-mail-address
        ;; Drop auto-save before decrypting without the y/n prompt.
        org-crypt-disable-auto-save t))

(defun +org-encrypt-entry-and-tag ()
  "Tag the entry :crypt: so every save re-encrypts it, then encrypt it now."
  (interactive)
  (require 'org-crypt)
  (save-excursion
    (org-back-to-heading t)
    (org-toggle-tag org-crypt-tag-matcher 'on))
  (org-encrypt-entry))

;; Keep generated anniversaries in a separate diary file.  `contacts.org'
;; remains a normal contact database and is never used as `diary-file'.
(setq diary-file (expand-file-name "anniversaries" org-directory)
      org-agenda-include-diary t
      diary-show-holidays-flag nil)

(defun +org-agenda-format-date (date)
  "Format the agenda DATE without the ISO week suffix."
  (replace-regexp-in-string " W[0-9][0-9]\\'" ""
                            (org-agenda-format-date-aligned date)))

(setq org-agenda-use-time-grid nil
      org-agenda-format-date #'+org-agenda-format-date)

(defun +org-agenda-start-today-h ()
  (setq-default org-agenda-start-day nil))

;; Apply after Doom sets its agenda defaults, including when Org loads lazily.
(add-hook 'org-load-hook #'+org-agenda-start-today-h 90)
(+org-agenda-start-today-h)

(setq org-agenda-custom-commands
      '(("d" "Day: agenda + active tasks"
         ((agenda "" ((org-agenda-span 1)
                      (org-agenda-overriding-header "Day-agenda:")
                      (org-agenda-skip-scheduled-if-done t)
                      (org-agenda-skip-deadline-if-done t)))
          (todo "TODO|PROJ|STRT"
                ((org-agenda-overriding-header "Active tasks without SCHEDULED")
                 (org-agenda-todo-ignore-scheduled 'all)))))
        ("h" "personal tasks" tags-todo "personal")
        ("w" "work tasks" tags-todo "work")
        ("r" "Review: week ahead + stuck items"
         ((agenda "" ((org-agenda-span 7)))
          (todo "WAIT" ((org-agenda-overriding-header "Waiting on")
                        (org-super-agenda-groups nil)))
          (todo "PROJ" ((org-agenda-overriding-header "Projects")
                        (org-super-agenda-groups nil)))))))

;; Desktop notification at the exact time of any timed SCHEDULED/DEADLINE.
(defvar +org-appt-timer nil)
(defvar +org-appt-save-timer nil)
;; Start the reminder timer even before the first Org or journal buffer.
(use-package! appt
  :demand t
  :config
  (setq appt-message-warning-time 0
        appt-display-interval 1
        appt-display-mode-line nil
        appt-audible nil)
  (defun +org-appt-notify (_min-to-app _new-time appt-msg)
    (dolist (msg (ensure-list appt-msg))
      ;; Drop the agenda tag column (inherited tags render as ":personal::").
      (setq msg (replace-regexp-in-string "[ \t]+:[^ \t]+:[ \t]*\\'" "" msg))
      (call-process "omarchy-notification-send" nil 0 nil
                    "--app-name" "Emacs" "-u" "normal" "--sticky" "-g" "󰢌"
                    "Напоминание" msg)))
  (setq appt-disp-window-function #'+org-appt-notify
        appt-delete-window-function #'ignore)
  (appt-activate 1)
  (defun +org-refresh-appt ()
    (when (timerp +org-appt-save-timer)
      (cancel-timer +org-appt-save-timer)
      (setq +org-appt-save-timer nil))
    ;; Keep "No event to add" / "Added N events" out of the echo area
    ;; (they still land in *Messages*).
    (let ((inhibit-message t))
      (org-agenda-to-appt t)))
  ;; Cancel the previous timer so config reloads don't stack them.
  ;; First tick runs right away, so no separate initial refresh.
  (when (timerp +org-appt-timer) (cancel-timer +org-appt-timer))
  (setq +org-appt-timer (run-at-time nil (* 10 60) #'+org-refresh-appt))
  ;; Clear the old global hook when this config is reloaded.
  (remove-hook 'org-capture-after-finalize-hook #'+org-refresh-appt)
  (defun +org-refresh-appt-after-capture-h ()
    (unless org-note-abort
      (+org-refresh-appt)))
  ;; Refresh after saving any agenda file, deferred to idle so :w stays instant.
  (add-hook 'after-save-hook
            (defun +org-refresh-appt-on-save-h ()
              (when (and (derived-mode-p 'org-mode) (org-agenda-file-p))
                ;; Debounce: a burst of saves gives one refresh.
                (when (timerp +org-appt-save-timer)
                  (cancel-timer +org-appt-save-timer))
                (setq +org-appt-save-timer
                      (run-with-idle-timer 1 nil #'+org-refresh-appt))))))

(use-package! org-super-agenda
  :after org-agenda
  :config
  (setq org-super-agenda-groups
        '((:name "Overdue" :deadline past :scheduled past)
          (:name "High priority" :priority "A")
          (:name "Today" :time-grid t :deadline today :scheduled today)
          (:name "Waiting" :todo "WAIT")
          (:name "Projects" :todo "PROJ")
          (:name "work" :tag "work")
          (:name "personal" :tag "personal")))
  (org-super-agenda-mode)
  ;; Header lines carry a non-evil keymap copy that outranks evil; restore
  ;; the evil-collection keys there.
  (define-key org-super-agenda-header-map "j" #'org-agenda-next-line)
  (define-key org-super-agenda-header-map "k" #'org-agenda-previous-line)
  (define-key org-super-agenda-header-map "x" #'org-agenda-bulk-action)
  (define-key org-super-agenda-header-map "u" #'org-agenda-undo)
  (define-key org-super-agenda-header-map "m" #'org-agenda-bulk-toggle)
  (define-key org-super-agenda-header-map "p" #'org-agenda-previous-line)
  (define-key org-super-agenda-header-map "L" #'org-agenda-do-date-later)
  (define-key org-super-agenda-header-map "H" #'org-agenda-do-date-earlier)
  (define-key org-super-agenda-header-map "S" #'org-agenda-filter-remove-all))

(use-package! org-modern-indent
  :hook (org-indent-mode . org-modern-indent-mode))

;; org-appear itself is enabled by org +pretty; just tune it.
(after! org-appear
  (setq org-appear-autoemphasis t
        org-appear-autolinks t
        org-appear-autosubmarkers t
        org-appear-delay 0))

;; Repeating TODOs come back with their checkboxes unchecked (review.org).
(add-hook 'org-todo-repeat-hook #'org-reset-checkbox-state-subtree)

;; org-lint flags :AUTHOR: etc. in drawers as "misspelled export option";
;; they're plain metadata here.
(after! org-lint
  (setq org-lint--checkers
        (seq-remove (lambda (c) (eq (org-lint-checker-name c) 'misspelled-export-option))
                    org-lint--checkers)))

;; No flycheck in org: frees C-c ! (inactive timestamp); org-lint stays manual.
(after! flycheck
  (setq flycheck-global-modes '(not org-mode org-journal-mode)))

;; Region screenshot on Wayland (`org-download-screenshot').
(after! org-download
  (setq org-download-screenshot-method "grim -g \"$(slurp)\" %s"))

;;; Journal

;; Calendar marks, journal commands and file detection have autoloads.
(use-package! org-journal
  :defer t
  :custom
  (org-journal-prefix-key "C-c j ")
  (org-journal-dir "~/.local/src/datagrip/journal/")
  (org-journal-find-file-fn #'find-file)  ; reuse a window, don't split
  (org-journal-date-format "[%Y-%m-%d]:")
  (org-journal-file-type 'monthly)
  (org-journal-file-format "%Y-%m")
  (org-journal-time-format "")  ; "** text", no date/time prefix
  (org-journal-time-prefix "** ")
  (org-journal-enable-cache t)
  (org-journal-file-header "#+TITLE: Journal %Y-%m\n")
  (org-journal-skip-carryover-drawers '("LOGBOOK"))
  (org-journal-carryover-delete-empty-journal 'ask)
  :config
  ;; Set only in buffers where `org-journal-new-entry' just inserted an
  ;; entry; plain visits of a journal file save like normal buffers.
  (defvar-local +org-journal-close-on-save nil)
  (add-hook 'org-journal-after-entry-create-hook
            (defun +org-journal-mark-close-on-save-h ()
              (setq +org-journal-close-on-save t)))
  (add-hook 'org-journal-after-entry-create-hook
            (defun +org-journal-enter-insert-state-h ()
              (when (bound-and-true-p evil-mode)
                (evil-insert-state))))

  (defun +org-journal-close-buffer ()
    "Close the journal buffer, deleting its window if another is available."
    (if (one-window-p t)
        (kill-buffer (current-buffer))
      (kill-buffer-and-window)))

  (defun +org-journal-save-entry-and-exit ()
    "Save and close the buffer if it holds a fresh entry."
    (interactive)
    (save-buffer)
    (when +org-journal-close-on-save
      (+org-journal-close-buffer)))
  (define-key org-journal-mode-map (kbd "C-x C-s") #'+org-journal-save-entry-and-exit)

  (defun +org-journal-save-and-quit ()
    "Save and close the journal buffer."
    (interactive)
    (save-buffer)
    (+org-journal-close-buffer))

  ;; Buffer-local `:w' = save (+close if fresh entry); `:wq'/`:x' = always close.
  (add-hook 'org-journal-mode-hook
            (defun +org-journal-evil-w-saves-and-exits-h ()
              (setq-local evil-ex-commands (copy-alist evil-ex-commands))
              (evil-ex-define-cmd "w[rite]" #'+org-journal-save-entry-and-exit)
              (dolist (cmd '("wq" "x[it]"))
                (evil-ex-define-cmd cmd #'+org-journal-save-and-quit)))))

;; Keep these available outside journal buffers, including before journal loads.
(map! "C-c j j" #'org-journal-new-entry
      "C-c j s" #'org-journal-search)

;; Target of the "j" capture template. Opens the file without displaying it
;; (org-capture pops its own indirect buffer) and passes PREFIX so
;; org-journal skips its own heading — the template supplies it.
(defun +org-journal-capture-location ()
  (let ((org-journal-find-file-fn (lambda (file) (set-buffer (find-file-noselect file)))))
    (org-journal-new-entry t))
  (unless (eq org-journal-file-type 'daily)
    (org-narrow-to-subtree))
  (goto-char (point-max)))

;;; Books (books.org): show :AUTHOR: after each heading

(defun my/org-author-refresh ()
  "Show :AUTHOR: property after org headings (display-only overlay)."
  (interactive)
  (org-with-wide-buffer
   (remove-overlays (point-min) (point-max) 'my-org-author t)
   (goto-char (point-min))
   (while (re-search-forward org-heading-regexp nil t)
     (when-let ((author (org-entry-get (point) "AUTHOR")))
       (let ((ov (make-overlay (1- (line-end-position)) (line-end-position))))
         (overlay-put ov 'my-org-author t)
         (overlay-put ov 'after-string
                      (propertize (concat "  — " author) 'face 'shadow)))))))

(define-minor-mode my/org-author-mode
  "Show author after book name."
  :lighter " Auth"
  (if my/org-author-mode
      (progn (my/org-author-refresh)
             (add-hook 'after-save-hook #'my/org-author-refresh nil t))
    (org-with-wide-buffer
     (remove-overlays (point-min) (point-max) 'my-org-author t))
    (remove-hook 'after-save-hook #'my/org-author-refresh t)))

(add-hook 'org-mode-hook
          (defun my/org-author-maybe-enable-h ()
            (when (and buffer-file-name
                       (string= (file-name-nondirectory buffer-file-name) "books.org"))
              (my/org-author-mode 1))))

;;; Misc

(setq projectile-project-search-path '("~/.local/src/"))

;; Silences the warning on inserting the date snippet.
(require 'warnings)
(add-to-list 'warning-suppress-types '(yasnippet backquote-change))

(after! writeroom-mode
  (add-hook 'writeroom-mode-enable-hook
            (defun +writeroom-hide-line-numbers-h ()
              (display-line-numbers-mode -1)))
  (add-hook 'writeroom-mode-disable-hook
            (defun +writeroom-show-line-numbers-h ()
              (display-line-numbers-mode 1))))

;; Scratch has no file: make `:w'/`:wq'/`:x' persist it and close the window.
(defun +scratch-save-and-close ()
  "Persist the current scratch buffer and close its window."
  (interactive)
  (doom-persist-scratch-buffer-h)
  (quit-window))

(defun +scratch-evil-w-saves-and-closes-h ()
  (when (memq (current-buffer) (bound-and-true-p doom-scratch-buffers))
    (setq-local evil-ex-commands (copy-alist evil-ex-commands))
    (dolist (cmd '("w[rite]" "wq" "x[it]"))
      (evil-ex-define-cmd cmd #'+scratch-save-and-close))))
(add-hook 'doom-scratch-buffer-created-hook #'+scratch-evil-w-saves-and-closes-h)
;; A major-mode change wipes buffer-locals; re-apply.
(add-hook 'after-change-major-mode-hook #'+scratch-evil-w-saves-and-closes-h)

;; Daemon may start before Hyprland exports these; take them from a GUI client frame.
(defun +sync-session-env-from-frame-h ()
  "Copy Wayland session vars missing in the daemon env from the new frame's env."
  (when (display-graphic-p)
    (dolist (var '("WAYLAND_DISPLAY" "XDG_SESSION_TYPE" "XDG_CURRENT_DESKTOP"))
      (let ((env (default-toplevel-value 'process-environment))
            (val (getenv var (selected-frame))))
        (when (and val (not (stringp (getenv-internal var env))))
          (set-default-toplevel-value
           'process-environment (cons (concat var "=" val) env)))))))
(add-hook 'server-after-make-frame-hook #'+sync-session-env-from-frame-h)

;; Opens in a new terminal via plain `xdg-terminal-exec' (not the uwsm-based
;; omarchy-launch-* wrappers, which proved flaky).
(defun +open-file-in-editor ()
  "Open the current buffer's file in the default editor, in its own window."
  (interactive)
  (let* ((file (or (buffer-file-name) (user-error "Buffer is not visiting a file")))
         (editor-file (expand-file-name "~/.local/state/omarchy/defaults/editor"))
         (editor (if (file-readable-p editor-file)
                     (string-trim (with-temp-buffer
                                    (insert-file-contents editor-file)
                                    (buffer-string)))
                   "nvim"))
         ;; Client frame's env first: the daemon may lack WAYLAND_DISPLAY.
         (process-environment (append (frame-parameter nil 'environment)
                                      process-environment)))
    (start-process "term-editor" nil "xdg-terminal-exec" "-e" editor file)))

(defun +smart-kill-buffer ()
  "Offer to save a modified file-visiting buffer before killing it."
  (interactive)
  (when (and (buffer-modified-p) (buffer-file-name))
    (if (y-or-n-p "Save before killing? ")
        (save-buffer)
      ;; Skip `kill-buffer''s own C-level "kill anyway?" prompt.
      (set-buffer-modified-p nil)))
  (let ((kill-buffer-query-functions nil))
    (kill-current-buffer)))

(defun +dired-toggle ()
  "Jump to the current file in dired; from dired, return to where we came from."
  (interactive)
  (if (derived-mode-p 'dired-mode)
      (let ((origin (window-parameter nil '+dired-origin)))
        (if (buffer-live-p origin)
            (switch-to-buffer origin)
          (quit-window)))
    (set-window-parameter nil '+dired-origin (current-buffer))
    (dired-jump)))

;; Live filter of the listing; `g r' brings everything back.
(use-package! dired-narrow
  :after dired
  :config
  (map! :map dired-mode-map :n "/" #'dired-narrow))

;; Back to the English layout on leaving insert/replace for normal (as in nvim).
;; `evil-previous-state' is nil for freshly created buffers, which also run
;; this hook; only react in the buffer actually on screen.
(defun +evil-switch-to-english-layout-h ()
  (when (and (memq evil-previous-state '(insert replace))
             (eq (current-buffer) (window-buffer (selected-window))))
    (start-process "hypr-switch-en" nil (expand-file-name "~/.local/bin/hypr-switch-en"))))
(add-hook 'evil-normal-state-entry-hook #'+evil-switch-to-english-layout-h)

(use-package! kubel
  :commands (kubel)
  :config
  (setq kubel-use-namespace-list t)
  (require 'kubel-evil))

;; Doom limits the first snipe to the current line; search the whole screen.
(after! evil-snipe
  (setq evil-snipe-scope 'visible
        evil-snipe-repeat-scope 'visible
        evil-snipe-spillover-scope 'visible))

;;; Keybindings

;; Daemon: closing the last frame must not kill Emacs, and no prompt.
(global-set-key [remap delete-frame] #'delete-frame)

;; j/k as in LazyVim: screen lines without a count, real lines with one (5j).
(after! evil
  (evil-define-motion +evil-next-line-dwim (count)
    :type exclusive
    (if count (evil-next-line count) (evil-next-visual-line 1)))
  (evil-define-motion +evil-previous-line-dwim (count)
    :type exclusive
    (if count (evil-previous-line count) (evil-previous-visual-line 1)))
  (map! :nv "j" #'+evil-next-line-dwim
        :nv "k" #'+evil-previous-line-dwim))
;; Dashboard remaps only evil's own j/k commands to button navigation.
(when (modulep! :ui dashboard)
  (define-key! +dashboard-mode-map
    [remap +evil-next-line-dwim]     #'forward-button
    [remap +evil-previous-line-dwim] #'backward-button))

(map! "<f5>"    #'deadgrep
      "C-S-v"   #'yank                       ; Omarchy SUPER+V sends this to Emacs
      :n "f"    #'evil-avy-goto-char-2
      :n "gs l" #'evil-avy-goto-line
      :n "gs ." #'avy-resume
      :n ";x"   #'doom/toggle-scratch-buffer ; shadows evil's `;'
      :n ";e"   #'+open-file-in-editor)

;; `f' with labels in visual too; evil-snipe's override map outranks `:n'.
(map! :after evil-snipe
      :map evil-snipe-override-local-mode-map
      :v "f" #'evil-avy-goto-char-2)

(defun +consult-org-open-todos ()
  "Jump to an open task heading in the current file (any non-done keyword)."
  (interactive)
  (consult-org-heading "/!"))

(map! :after org :map org-mode-map :localleader
      :desc "Open tasks" "g t" #'+consult-org-open-todos)

;; Labels on minibuffer candidates (like `f' in the nvim snacks picker).
(after! vertico
  (map! :map vertico-map
        "C-'"  #'vertico-quick-exit     ; pick the labelled candidate
        "C-\"" #'vertico-quick-jump))  ; C-S-' : just move to it

;; Order matters: grab the old `SPC q' keymap before rebinding "q".
(map! :leader
      :desc "Quit/session" "Q" (lookup-key doom-leader-map (kbd "q"))
      :desc "Delete frame" "q" #'delete-frame)

(map! :leader
      "b d" #'+smart-kill-buffer
      "b k" #'+smart-kill-buffer
      :desc "Toggle dired" "e" #'+dired-toggle
      (:prefix "n"
       :desc "Find contact"   "b" #'org-contacts
       :desc "Open org index" "i" (cmd! (find-file (expand-file-name "index.org" org-directory)))
       (:prefix ("j" . "journal")
        :desc "New/today's entry" "j" #'org-journal-new-entry
        :desc "New entry on date" "d" #'org-journal-new-date-entry
        :desc "Search"            "s" #'org-journal-search
        :desc "Open calendar"     "c" #'calendar))
      (:prefix "o"
       :desc "Kubel"       "k" #'kubel
       :desc "Org capture" "c" #'org-capture)
      (:prefix "s"
       :desc "Grep (cwd)"     "g" #'+default/search-cwd
       :desc "Grep (project)" "G" #'+default/search-project
       :desc "Search org agenda headlines" "h" #'+default/org-notes-headlines)
      (:prefix "t"
       :desc "Re-sync Omarchy theme" "o" #'+omarchy-apply-theme))

(after! org
  (map! :map org-mode-map
        :localleader
        :desc "Copy subtree" "s y" #'org-copy-subtree
        (:prefix ("x" . "crypt")
         :desc "Encrypt entry (+ :crypt:)"     "e" #'+org-encrypt-entry-and-tag
         :desc "Decrypt entry"                 "d" #'org-decrypt-entry
         :desc "Encrypt all entries in buffer" "E" #'org-encrypt-entries
         :desc "Decrypt all entries in buffer" "D" #'org-decrypt-entries)))

;; evil-org's aR/ar start at (min (region-beginning) element-begin), and
;; region-beginning reads the stale mark in normal state: yaR/daR grabbed
;; everything from the last jump (gg, search) down. Use the mark only when
;; a region is really active (visual vaR extension keeps working).
(after! evil-org
  (defadvice! +evil-org-select-an-element-ignore-stale-mark-a (element)
    :override #'evil-org-select-an-element
    (let ((beg (org-element-property :begin element)))
      (list (if (region-active-p) (min (region-beginning) beg) beg)
            (org-element-property :end element)))))

;; evil-collection drops vanilla's `v a'/`v A'. Only `v A' shows entries
;; archived with `SPC m A' (they move to the archive file).
(after! org-agenda
  (map! :map org-agenda-mode-map
        :n "v a" #'org-agenda-archives-mode
        :n "v A" (cmd! (org-agenda-archives-mode 'files))))

;; Discoverable mirror of org-journal's raw calendar keys.
(after! calendar
  (calendar-set-date-style 'european)

  (map! :map calendar-mode-map
        :localleader
        (:prefix ("j" . "journal")
         :desc "Mark entries"    "m" #'org-journal-mark-entries
         :desc "Read entry"      "r" #'org-journal-read-entry
         :desc "Display entry"   "d" #'org-journal-display-entry
         :desc "New date entry"  "n" #'org-journal-new-date-entry
         :desc "Next entry"      "]" #'org-journal-next-entry
         :desc "Previous entry"  "[" #'org-journal-previous-entry)))

;;; Omarchy theme/font sync (sets `doom-theme' itself) — see +omarchy.el.
(load! "+omarchy")
