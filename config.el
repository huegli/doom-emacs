;;; config.el -*- lexical-binding: t; -*-

;;;; ─────────────────────────────────────────────────────────────
;;;; Identity
;;;; ─────────────────────────────────────────────────────────────
(setq user-full-name    "Nikolai Schlegel"
      user-mail-address "nikolai.schlegel@gmail.com")

;;;; ─────────────────────────────────────────────────────────────
;;;; Terminal-friendly UI
;;;; ─────────────────────────────────────────────────────────────
;; Host-specific UI: the "omarchy" machine uses the Nerd Font build of
;; JetBrains Mono. The theme is the same everywhere.
(defconst my/omarchy-host-p (string= (system-name) "omarchy")
  "Non-nil when running on the Omarchy Linux machine.")

;; A theme that renders well in 256-color and truecolor terminals.
(setq doom-theme 'my-doom-dracula)

;; Font settings only apply in GUI; keep here so switching to GUI still works.
(setq doom-font (font-spec :family (if my/omarchy-host-p
                                       "JetBrains Mono Nerd Font"
                                     "JetBrains Mono")
                           :size 13))

;; Terminal mouse, clipboard, cursor shape, and key disambiguation come from
;; the `(tty +osc)' module in init.el; the code below only fills its gaps:
;;   • xterm-mouse-mode        added to tty-setup-hook by the module
;;                             below Emacs 31; on 31+ Emacs enables it
;;                             itself (see hook below for the tmux gap)
;;   • clipboard              clipetty / OSC 52 (the +osc flag); see the
;;                            tmux/SSH_TTY fix below
;;   • key disambiguation     kkp (Kitty keyboard protocol), which also
;;                            separates C-i from TAB -- outside tmux only:
;;                            tmux (3.8) never answers kkp's `CSI ? u'
;;                            query, so kkp stays off in a tmux pane
;;
;; Deliberately NOT setting `xterm-extra-capabilities' to modifyOtherKeys:
;; that is a competing solution to the same problem kkp solves, and running
;; both risks garbled modifier keys. (Inside tmux, Emacs's term/tmux.el
;; turns modifyOtherKeys on by itself via `xterm-tmux-extra-capabilities'.)
;; Through iTerm2 -> SSH -> tmux -CC, neither request changes anything: a
;; probe on 2026-10-22 received the same legacy bytes (Ctrl-3 -> ESC) under
;; legacy, modifyOtherKeys 1/2, and kitty modes. If a chord like C-c C-l
;; misbehaves, check `M-x kkp-status' before adding anything back here.

;; Emacs 31's automatic xterm-mouse-mode detection queries the terminal
;; (XTVERSION) and only enables itself if the reply names a known-good
;; terminal (iTerm2, kitty, foot, alacritty, contour). Inside tmux, tmux
;; answers that query itself ("tmux 3.7c") instead of forwarding it to
;; iTerm2, so the match always fails and mouse support never auto-enables
;; under tmux -- confirmed 2026-09-28 against the installed tmux binary.
;;
;; xterm-mouse-mode only gets clicks and selection working: it decodes
;; SGR mouse sequences into Emacs mouse/wheel events, but the code that
;; *binds* <wheel-up>/<wheel-down> to scrolling lives in mwheel.el, and
;; that file is normally pulled in by GUI startup code (term/ns-win.el,
;; term/x-win.el) which never runs on a terminal-only frame. Confirmed
;; via `emacs -Q --batch': (featurep 'mwheel) is nil at startup, and
;; (lookup-key (current-global-map) [wheel-up]) is nil until
;; `mouse-wheel-mode' is invoked explicitly -- hence "<wheel-up> is
;; undefined". Force it on here the same way as xterm-mouse-mode above.
(add-hook 'tty-setup-hook
          (lambda ()
            (unless xterm-mouse-mode
              (xterm-mouse-mode 1))
            (unless (and (featurep 'mwheel) mouse-wheel-mode)
              (mouse-wheel-mode 1))))

;; Clipboard (OSC 52) inside tmux over SSH. clipetty -- the +osc half of
;; `(tty +osc)' -- sends OSC 52 straight to $SSH_TTY whenever that is set,
;; bypassing tmux. Inside tmux that variable can't be trusted: tmux copies
;; it into its global environment when the server starts and never updates
;; it (SSH_TTY is not in `update-environment'). After reconnecting and
;; re-attaching (`tmux -CC new-session -A'), it names a pty that is gone --
;; every kill fails with "clipetty--emit: Opening output file: Operation not
;; permitted, /dev/ttysNNN" (macOS gives EPERM, not ENOENT, for a missing
;; /dev node) -- or one reused by another login, which silently gets the
;; clipboard instead. Even a fresh value is wrong
;; here: with iTerm2's SSH integration, $SSH_TTY is that integration's own
;; channel, not the terminal Emacs is drawn on.
;;
;; So inside tmux, ignore SSH_TTY: clipetty then writes to this pane, wrapped
;; in tmux's DCS passthrough (needs `allow-passthrough on' in ~/.tmux.conf).
;; Verified 2026-10-22 from a tmux pane through iTerm2 -> SSH -> tmux -CC:
;; that sequence lands on the local clipboard.
(defun my/clipetty-tty-ignore-ssh-in-tmux-a (args)
  "Filter ARGS of `clipetty--tty' (SSH-TTY TMUX): drop SSH-TTY inside tmux."
  (pcase-let ((`(,ssh-tty ,tmux) args))
    (list (unless tmux ssh-tty) tmux)))

(defun my/clipetty-dcs-wrap-ignore-ssh-in-tmux-a (args)
  "Filter ARGS of `clipetty--dcs-wrap' (STRING TMUX TERM SSH-TTY): same."
  (pcase-let ((`(,string ,tmux ,term ,ssh-tty) args))
    (list string tmux term (unless tmux ssh-tty))))

(after! clipetty
  (advice-add 'clipetty--tty :filter-args #'my/clipetty-tty-ignore-ssh-in-tmux-a)
  (advice-add 'clipetty--dcs-wrap :filter-args
              #'my/clipetty-dcs-wrap-ignore-ssh-in-tmux-a))

;; Ctrl-SPC and Ctrl-2 … Ctrl-8 have legacy control codes (NUL, ESC, C-\ …),
;; so xterm.el's table of modifyOtherKeys / CSI u key reports leaves them out
;; ("Not all C-DIGIT keys have a distinct binding"). Without these entries,
;; a terminal that does send them distinctly gets its key silently dropped.
;; Nothing in the iTerm2 -> tmux -CC chain sends them by itself (see above);
;; an iTerm2 key mapping such as Ctrl-3 -> Send Escape Sequence "[27;5;51~"
;; does, and these entries decode it back into C-3.
(defun my/tty-decode-ctrl-keys-h ()
  (dolist (key '((32 . ?\C-\s) (50 . ?\C-2) (51 . ?\C-3) (52 . ?\C-4)
                 (53 . ?\C-5) (54 . ?\C-6) (55 . ?\C-7) (56 . ?\C-8)))
    (define-key input-decode-map (format "\e[27;5;%d~" (car key)) (vector (cdr key)))
    (define-key input-decode-map (format "\e[%d;5u" (car key)) (vector (cdr key)))))
(add-hook 'tty-setup-hook #'my/tty-decode-ctrl-keys-h)

;; Line numbers off in terminal for speed; toggle with C-c t l.
(setq display-line-numbers-type nil)

;; Softer scrolling in TTY.
(setq scroll-margin 3
      scroll-conservatively 101)

;;;; ─────────────────────────────────────────────────────────────
;;;; Structural editing everywhere Lispy
;;;; ─────────────────────────────────────────────────────────────
(defvar my/lisp-mode-hooks
  '(emacs-lisp-mode-hook
    lisp-mode-hook
    lisp-data-mode-hook
    sly-mrepl-mode-hook
    scheme-mode-hook
    geiser-repl-mode-hook
    racket-mode-hook
    racket-repl-mode-hook
    clojure-mode-hook
    clojurescript-mode-hook
    clojurec-mode-hook
    cider-repl-mode-hook
    hy-mode-hook
    inferior-hy-mode-hook))

(dolist (hook my/lisp-mode-hooks)
  (add-hook hook #'rainbow-delimiters-mode)
  (add-hook hook #'aggressive-indent-mode))

;; Doom's smartparens is on by default; if you prefer paredit strictness:
;; (dolist (hook my/lisp-mode-hooks) (add-hook hook #'paredit-mode))

;; Modal sexp editing comes from the `:editor lispy' module (init.el), which
;; already enables lispy-mode in Lisp buffers — no manual hooks needed.
;; Without evil there's no lispyville layer, so lispy's single-letter commands
;; work directly whenever point sits on a paren. To opt a mode out:
;;   (remove-hook 'racket-mode-hook #'lispy-mode)

;;;; ─────────────────────────────────────────────────────────────
;;;; Common Lisp — SLY
;;;;
;;;;   SBCL               : launched by SLY as an inferior process.
;;;;   LispWorks console  : ~/.local/bin/sly-lw-console, a saved LispWorks
;;;;                        image, launched by SLY as an inferior process
;;;;                        the same way as SBCL.
;;;;   LispWorks (attach) : connect to an already-running Slynk server on
;;;;                        127.0.0.1:4005. Start Slynk inside LispWorks with:
;;;;                          (ql:quickload :slynk)
;;;;                          (slynk:create-server :port 4005 :dont-close t)
;;;;                        or load ~/quicklisp/dists/.../slynk-loader.lisp.
;;;; ─────────────────────────────────────────────────────────────
(after! sly
  (setq inferior-lisp-program "sbcl"
        sly-default-lisp     'sbcl)

  (setq sly-lisp-implementations
        '((sbcl              ("sbcl" "--dynamic-space-size" "4096"))
          (lispworks-console ("sly-lw-console"))))

  ;; Default host/port for `sly-connect' — matches your LispWorks Slynk.
  (setq sly-net-coding-system 'utf-8-unix)

  ;; Nice-to-haves loaded via packages.el
  (add-to-list 'sly-contribs 'sly-macrostep)
  (add-to-list 'sly-contribs 'sly-repl-ansi-color))

;;;; ─────────────────────────────────────────────────────────────
;;;; No auto-start: the REPL appears only when you ask for it
;;;;
;;;; Doom's :lang common-lisp module puts `+common-lisp-init-sly-h' on
;;;; `sly-mode-hook', and that function fires the moment any Lisp buffer
;;;; turns on sly-mode — opening a single .lisp file launches SBCL.
;;;;
;;;; Setting `sly-auto-start' to 'never is NOT sufficient: the hook
;;;; let-binds it to 'always around its own call, so it overrides whatever
;;;; you configure. The hook itself has to be removed.
;;;;
;;;; Side benefit: that hook also installs `+common-lisp--cleanup-sly-maybe-h'
;;;; on `kill-buffer-hook', which quits the Lisp when the last SLY buffer
;;;; closes. Harmless for an inferior SBCL, but for LispWorks — where SLY is
;;;; attached to a long-running external image — it would kill your session.
;;;; Removing the hook removes that hazard too.
;;;; ─────────────────────────────────────────────────────────────
(after! sly
  (remove-hook 'sly-mode-hook #'+common-lisp-init-sly-h)
  (setq sly-auto-start 'never
        ;; `sly' otherwise offers to reuse an open connection; our own
        ;; command decides that, so keep plain `sly' predictable.
        sly-command-switch-to-existing-lisp 'never))

(defun my/sly-connect-lispworks ()
  "Attach SLY to a LispWorks Slynk server on localhost:4005.
Errors with setup instructions when nothing is listening."
  (interactive)
  (condition-case nil
      (sly-connect "localhost" 4005)
    (file-error
     (user-error
      (concat "Nothing listening on localhost:4005. "
              "In the LispWorks listener: (ql:quickload :slynk) "
              "then (slynk:create-server :port 4005 :dont-close t)")))))

(defun my/sly-repl-dwim (&optional ask)
  "Show the SLY REPL, asking which Lisp to use when not connected.

When a connection already exists, just switch to its REPL. Otherwise
ask for SBCL (started here as an inferior process), the LispWorks
console image (started here as an inferior process — see
`sly-lisp-implementations'), or an already-running LispWorks image
(attached to via Slynk on localhost:4005).

With \\[universal-argument] ASK, prompt even when connected, so you can
open a second Lisp alongside the first."
  (interactive "P")
  (if (and (sly-connected-p) (not ask))
      ;; `call-interactively' matters. `sly-mrepl' takes a DISPLAY-ACTION
      ;; argument and does nothing visible without it — a plain
      ;; (sly-mrepl) finds or creates the buffer and silently returns it.
      ;; The display behaviour (select the window if the REPL is already
      ;; visible, else switch to it) lives in its `interactive' spec, so
      ;; go through that rather than reimplementing it here.
      (call-interactively #'sly-mrepl)
    (let ((read-answer-short t))
      (pcase (read-answer
              "Which Lisp? "
              '(("sbcl"    ?s "start a new inferior SBCL")
                ("console" ?l "start the LispWorks console (sly-lw-console)")
                ("connect" ?c "attach to LispWorks Slynk on localhost:4005")
                ("quit"    ?q "do nothing")))
        ("sbcl"    (sly 'sbcl))
        ("console" (sly 'lispworks-console))
        ("connect" (my/sly-connect-lispworks))
        (_         (message "No REPL started"))))))

;; Take over C-c C-z.
;;
;; Binding the key directly does NOT work. sly-mrepl.el sets
;;   (define-key sly-mode-map (kbd "C-c C-z") 'sly-mrepl)
;; inside its `define-sly-contrib' (:on-load ...) block, and Doom runs
;; `sly-setup' from `after-init-hook' — after this file has finished
;; loading. So any define-key here, even behind `after! sly-mrepl', is
;; applied first and then overwritten.
;;
;; A command remap is immune to load order: key lookup finds `sly-mrepl'
;; and then resolves [remap sly-mrepl] in the active maps, whenever each
;; was installed. It also catches any other key bound to `sly-mrepl'.
;; Direct calls like (sly-mrepl) below are unaffected — remapping applies
;; to key lookup only.
(after! sly
  (define-key sly-mode-map [remap sly-mrepl] #'my/sly-repl-dwim))

;; Offline HyperSpec — after first use it's cached and works without network.
(after! clhs
  (setq common-lisp-hyperspec-root
        (expand-file-name "HyperSpec/" (or (getenv "XDG_DATA_HOME") "~/.local/share"))))

;;;; ─────────────────────────────────────────────────────────────
;;;; Racket (racket-mode is the primary Racket experience)
;;;; ─────────────────────────────────────────────────────────────
(after! racket-mode
  (add-hook 'racket-mode-hook #'racket-xp-mode)   ; background analysis
  (setq racket-show-functions '(racket-show-echo-area)))

;;;; ─────────────────────────────────────────────────────────────
;;;; Scheme — Geiser with Chez + Racket back-ends (no Guile)
;;;;
;;;; Use `racket-mode' for .rkt buffers by default; use Geiser for .scm/.ss
;;;; and for opening a Chez or Racket REPL from anywhere:
;;;;   M-x geiser-chez    or   C-c r z
;;;;   M-x geiser-racket  or   C-c r R
;;;; ─────────────────────────────────────────────────────────────
(after! geiser
  (setq geiser-active-implementations '(chez racket)
        geiser-default-implementation 'chez
        geiser-repl-history-filename
        (expand-file-name "geiser-history" doom-cache-dir)))

(after! geiser-chez
  (setq geiser-chez-binary "chez"))     ; Homebrew installs `chez' on PATH

(after! geiser-racket
  ;; Homebrew's Racket cask puts `racket' on PATH.
  (setq geiser-racket-binary "racket"))

;;;; ─────────────────────────────────────────────────────────────
;;;; Clojure — CIDER + clojure-lsp
;;;; ─────────────────────────────────────────────────────────────
(after! cider
  (setq cider-repl-display-help-banner nil
        cider-save-file-on-load        t
        cider-prompt-for-symbol        nil
        cider-repl-pop-to-buffer-on-connect 'display-only
        cider-font-lock-dynamically    '(macro core function var deprecated)
        cider-eldoc-display-for-symbol-at-point t))

;; Doom's clojure module already wires clojure-lsp via lsp-mode.
;; If you'd rather use Eglot:
;; (setq +lsp-defer-shutdown 5)
;; (add-hook 'clojure-mode-hook #'eglot-ensure)

;;;; ─────────────────────────────────────────────────────────────
;;;; Hy — sits on top of Python venvs (uv-friendly)
;;;; ─────────────────────────────────────────────────────────────
(use-package! hy-mode
  :mode ("\\.hy\\'" . hy-mode)
  :interpreter ("hy" . hy-mode)
  :config
  (setq hy-shell-interpreter "hy"
        hy-shell-use-control-codes t)
  ;; Pick up the uv-managed venv automatically via direnv.
  (add-hook 'hy-mode-hook #'eldoc-mode))

;;;; ─────────────────────────────────────────────────────────────
;;;; Global REPL launcher — leader is C-c (non-evil)
;;;;
;;;; IMPORTANT: C-c l is Doom's LOCALLEADER when evil is disabled, so the
;;;; launcher group cannot live on `l'. It sits on C-c r ("run / repl").
;;;; Verify C-c r is free in your setup with:  C-h k C-c r
;;;;
;;;; Per-mode eval/docs/test commands live on the localleader instead — see
;;;; unify-lisp-keys.el, loaded at the bottom of this file.
;;;; ─────────────────────────────────────────────────────────────
(map! :leader
      (:prefix-map ("r" . "run/repl")
       :desc "SLY: ask SBCL or LispWorks"   "s" #'my/sly-repl-dwim
       :desc "SLY: start SBCL"              "S" (cmd! (sly 'sbcl))
       :desc "SLY: connect LispWorks :4005" "w" #'my/sly-connect-lispworks
       :desc "SLY: connect (prompt)"        "C" #'sly-connect
       :desc "CIDER: jack-in Clojure"       "c" #'cider-jack-in-clj
       :desc "CIDER: jack-in ClojureScript" "j" #'cider-jack-in-cljs
       :desc "Racket: run buffer"           "k" #'racket-run
       :desc "Geiser: Racket REPL"          "R" #'geiser-racket
       :desc "Geiser: Chez REPL"            "z" #'geiser-chez
       :desc "Hy: run REPL"                 "h" #'run-hy))

;; Load the cross-Lisp unified localleader grammar (C-c l …).
(load! "unify-lisp-keys")

;;;; ─────────────────────────────────────────────────────────────
;;;; Treemacs: auto sidebar by width
;;;; ─────────────────────────────────────────────────────────────
;; Open treemacs automatically on wide terminals (>= 100 columns), close it
;; on narrow ones, and follow live resizes in iTerm2/tmux. A manual open/close
;; anywhere disables the automation globally until `my/treemacs-auto-resume'.
;;
;; Verified 2026-10-20: `window-size-change-functions' fires on TTY resizes,
;; initial startup, and window splits (`C-x 3' / `C-x 1'); the handler must be
;; idempotent, so all work is gated on a state change.
;;
;; Open risk: this path autoloads treemacs during startup. A previous attempt
;; to `(require 'treemacs)' in a daemon/emacsclient session hung; if that
;; reproduces here, add a `(daemonp)' guard around the auto-open path.

(defcustom my/treemacs-min-width 100
  "Minimum frame width (columns) for automatically showing the treemacs sidebar."
  :type 'integer)

(defvar my/treemacs-auto-debounce-delay 0.2
  "Seconds to wait before syncing treemacs after a resize.")

(defvar my/treemacs--user-override nil
  "Non-nil when the user manually changed sidebar visibility.
Stops the auto-width behaviour in all frames until
`my/treemacs-auto-resume' clears it.")

(defun my/treemacs-visible-p ()
  "Return non-nil if a treemacs window is visible in the selected frame."
  (and (featurep 'treemacs)
       (treemacs-get-local-window)))

(defun my/treemacs-auto-sync (frame)
  "Sync treemacs visibility for FRAME based on its current width.
Run from a timer inside `with-selected-frame'."
  (when (frame-live-p frame)
    (with-selected-frame frame
      (let ((wide (>= (frame-width frame) my/treemacs-min-width))
            (shown (frame-parameter frame 'my/treemacs-auto-shown))
            (actual (my/treemacs-visible-p)))
        ;; Global override: any manual open/close in any frame disables all.
        (unless my/treemacs--user-override
          ;; Override detection: recorded state differs from actual state.
          (when (and shown
                     (or (and (eq shown 'shown) (not actual))
                         (and (eq shown 'hidden) actual)))
            (setq my/treemacs--user-override t)
            (message "Treemacs auto-sidebar disabled by manual change"))
          (unless my/treemacs--user-override
            (if wide
                ;; Wide: show treemacs if not already visible.
                (unless actual
                  (let ((root (doom-project-root)))
                    (when (and root
                               (not (string= (expand-file-name root)
                                             (expand-file-name "~"))))
                      (save-selected-window
                        (let ((inhibit-message t))
                          (treemacs-add-and-display-current-project-exclusively)))
                      ;; Record only on success; if skipped, stay pending.
                      (when (my/treemacs-visible-p)
                        (set-frame-parameter frame 'my/treemacs-auto-shown 'shown)))))
              ;; Narrow: hide treemacs unless it's the only window.
              (when actual
                (unless (one-window-p)
                  (ignore-errors (delete-window actual)))
                (set-frame-parameter frame 'my/treemacs-auto-shown 'hidden)))
            ;; Remember last width decision for idempotency.
            (set-frame-parameter frame 'my/treemacs-wide wide)))))))

(defun my/treemacs-auto-schedule (frame)
  "Cancel and restart the treemacs auto-sync timer for FRAME.
Installed on `window-size-change-functions'."
  (when (frame-live-p frame)
    (let ((timer (frame-parameter frame 'my/treemacs-auto-timer)))
      (when timer
        (cancel-timer timer)))
    (set-frame-parameter
     frame 'my/treemacs-auto-timer
     (run-with-timer my/treemacs-auto-debounce-delay nil
                     #'my/treemacs-auto-sync frame))))

(add-hook 'window-size-change-functions #'my/treemacs-auto-schedule)

(defun my/treemacs-auto-on-first-file ()
  "Retry opening treemacs once a file is loaded, if the frame is wide.
At startup the current buffer is usually the dashboard (`default-directory'
is `~'), so the initial resize hook skips it; this catches the first real
file."
  (let ((frame (selected-frame)))
    (when (and (>= (frame-width frame) my/treemacs-min-width)
               (not (frame-parameter frame 'my/treemacs-auto-shown))
               (not my/treemacs--user-override))
      (my/treemacs-auto-sync frame)
      (when (frame-parameter frame 'my/treemacs-auto-shown)
        (remove-hook 'doom-first-file-hook #'my/treemacs-auto-on-first-file)))))

(add-hook 'doom-first-file-hook #'my/treemacs-auto-on-first-file)

(defun my/treemacs-auto-resume ()
  "Resume treemacs auto-sidebar in all live frames."
  (interactive)
  (setq my/treemacs--user-override nil)
  (dolist (frame (frame-list))
    (when (frame-live-p frame)
      (set-frame-parameter frame 'my/treemacs-auto-shown nil)
      (set-frame-parameter frame 'my/treemacs-wide nil)
      (my/treemacs-auto-sync frame))))

;;;; ─────────────────────────────────────────────────────────────
;;;; Small quality-of-life
;;;; ─────────────────────────────────────────────────────────────
(setq-default fill-column 100)
(setq confirm-kill-emacs nil            ; don't nag in a terminal session
      make-backup-files    nil
      auto-save-default    t
      auto-save-interval   200
      require-final-newline t
      indent-tabs-mode     nil)

;; Larger undo history for long REPL sessions.
(setq undo-limit         (* 80 1024 1024)
      undo-strong-limit  (* 120 1024 1024)
      undo-outer-limit   (* 240 1024 1024))

;; Show trailing whitespace only in prog buffers.
(add-hook 'prog-mode-hook (lambda () (setq show-trailing-whitespace t)))

;; Terminal Magit is heavy; keep status hunks visible.
(after! magit
  (setq magit-diff-refine-hunk 'all))

;;;; Omarchy Linux integration
;;;; ─────────────────────────────────────────────────────────────
;; Loads the omarchy-emacs package's integration (theme + font sync, file
;; watchers, shell setup) when it is installed; a no-op on the Mac.
;; That file is written for a vanilla ~/.config/emacs setup, so two of its
;; assumptions need adjusting under Doom:
;;  - It finds `omarchy-theme' with a plain `locate-file' over
;;    `custom-theme-load-path', which skips symbol entries. Doom's themes
;;    dir is only there as the symbol `custom-theme-directory', and the
;;    string it adds itself (~/.config/emacs/themes) is Doom's install dir,
;;    so the lookup returns nil and `load-file' signals at startup.
;;  - It points bash's --rcfile at `user-emacs-directory', which Doom
;;    redirects to its cache dir; our copy lives in `doom-user-dir'.
(let ((omarchy--system-file "/usr/share/omarchy-emacs/config/omarchy.el"))
  (when (file-exists-p omarchy--system-file)
    (add-to-list 'custom-theme-load-path
                 (expand-file-name "themes/" doom-user-dir))
    ;; Keep `my-doom-dracula' on every machine: make the package's theme
    ;; application a no-op (it runs at load and on every Omarchy theme
    ;; change). Advice added before the load survives the later `defun'.
    ;; Font syncing (`omarchy-apply-font') is left untouched.
    (advice-add 'omarchy-apply-theme :override #'ignore)
    (load omarchy--system-file)
    (setq explicit-bash-args
          `("--noediting" "--rcfile"
            ,(expand-file-name "shell-bashrc" doom-user-dir) "-i"))))

;; Right-click (mouse-3) emulation in the terminal. `xterm-mouse-mode'
;; delivers real right-clicks as mouse-3; by default that only extends the
;; region (`mouse-save-then-kill'). `context-menu-mode' turns it into a
;; popup menu, and `C-c m' opens the same menu from the keyboard.
(context-menu-mode 1)
(global-set-key (kbd "C-c m") #'context-menu-open)

;; Doom's `+cc-init-ffap-integration-h' only knows c/c++ modes: its `pcase'
;; returns nil for `objc-mode', so `add-to-list' signals (setting-constant nil)
;; on every .m/.mm buffer. Skip the hook there (ffap loses project include
;; paths in Objective-C buffers; nothing else depends on it).
(remove-hook 'objc-mode-local-vars-hook #'+cc-init-ffap-integration-h)
