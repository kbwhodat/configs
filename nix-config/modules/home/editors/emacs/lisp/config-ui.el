;;; config-ui.el --- Theme, font, modeline, frame, browse-url -*- lexical-binding: t; -*-
;;; Commentary:
;; Theme and font are deferred to window-setup-hook.
;;; Code:

(setq ring-bell-function 'ignore
      visible-bell nil)

;; Unbound keys do nothing, not "<key> is undefined".
(advice-add 'undefined :override #'ignore)

(setq display-line-numbers-type 'relative)

;; --- modeline ---
(defvar-local my/modeline--project nil
  "(DIRECTORY NAME HEAD-FILE): this buffer's project name and its git
HEAD file, looked up once per directory so redisplay never walks the
file system.")

(defun my/modeline--lookup ()
  (unless (equal (car my/modeline--project) default-directory)
    (setq my/modeline--project
          (cons default-directory
                (unless (file-remote-p default-directory)
                  (list (when-let* ((pr (project-current)))
                          (project-name pr))
                        (when-let* ((top (locate-dominating-file
                                          default-directory ".git")))
                          (expand-file-name ".git/HEAD" top)))))))
  (cdr my/modeline--project))

(defun my/modeline-project ()
  "Name of the current buffer's project, or nil outside one."
  (car (my/modeline--lookup)))

(defvar my/modeline--branches (make-hash-table :test 'equal)
  "HEAD file -> (MTIME . BRANCH).")

(defun my/modeline-branch ()
  "Checked-out git branch for the current buffer, or nil.
Read from .git/HEAD and re-read only when that file changes, so it is
right for untracked files and dired too, and after a checkout made
outside emacs."
  (when-let* ((head (cadr (my/modeline--lookup)))
              (mtime (file-attribute-modification-time
                      (file-attributes head))))
    (let ((hit (gethash head my/modeline--branches)))
      (unless (equal (car hit) mtime)
        (setq hit (cons mtime
                        (with-temp-buffer
                          (insert-file-contents head)
                          (if (looking-at "ref: refs/heads/\\(.+\\)")
                              (match-string 1)
                            (buffer-substring (point-min)
                                              (min (point-max) 9))))))
        (puthash head hit my/modeline--branches))
      (cdr hit))))

(setq-default
 mode-line-format
 '((:eval
    (if (buffer-modified-p)
        (concat
         (propertize "   ● " 'face '(:foreground "#ffffff" :weight bold))
         (propertize "%b"    'face '(:foreground "#ffffff" :weight bold)))
      (concat
       (propertize "   ○ " 'face '(:weight bold))
       (propertize "%b"    'face '(:weight bold)))))
   mode-line-format-right-align
   (:eval (when-let* ((name (my/modeline-project)))
            (concat name
                    (when-let* ((branch (my/modeline-branch)))
                      (concat " · " branch))
                    "   ")))))

;; --- theme ---
(add-to-list 'custom-theme-load-path
             (expand-file-name "themes/doom-alabaster-theme" user-emacs-directory))
(add-to-list 'custom-theme-load-path
             (expand-file-name "themes/doom-alabaster-light-theme" user-emacs-directory))

(defvar my/dark-theme  'doom-alabaster
  "Dark theme used by `my/toggle-theme'.")
(defvar my/light-theme 'doom-alabaster-light
  "Light theme used by `my/toggle-theme' — Sublime Alabaster port.")
(defvar my/current-theme my/dark-theme
  "Theme currently applied.  Updated by `my/toggle-theme'.")

(defun my/apply-alabaster-tweaks ()
  "Brighten region/search faces under doom-alabaster."
  (custom-set-faces
   '(region  ((t (:background "#525868" :distant-foreground "#ffffff" :extend t))))
   '(window-divider             ((t (:foreground "#525868"))))
   '(window-divider-first-pixel ((t (:foreground "#525868"))))
   '(window-divider-last-pixel  ((t (:foreground "#525868")))))
  (dolist (spec '((isearch                "#5d4e16" t)
                  (evil-ex-search         "#5d4e16" t)
                  (lazy-highlight         "#3d3622" nil)
                  (evil-ex-lazy-highlight "#3d3622" nil)))
    (let ((face (nth 0 spec)) (bg (nth 1 spec)) (bold (nth 2 spec)))
      (when (facep face)
        (set-face-attribute face nil
                            :background bg
                            :foreground "#fde68a"
                            :weight (if bold 'bold 'normal)
                            :underline nil
                            :box nil)))))

(defun my/clear-alabaster-tweaks ()
  "Reset alabaster-tuned faces so the active theme's own colors win."
  (custom-set-faces
   '(region  ((t nil)))
   '(window-divider             ((t nil)))
   '(window-divider-first-pixel ((t nil)))
   '(window-divider-last-pixel  ((t nil))))
  (dolist (face '(isearch evil-ex-search lazy-highlight evil-ex-lazy-highlight))
    (when (facep face)
      (set-face-attribute face nil
                          :background 'unspecified
                          :foreground 'unspecified
                          :weight 'unspecified
                          :underline 'unspecified
                          :box 'unspecified))))

(defun my/load-current-theme ()
  "Activate `my/current-theme' and apply alabaster-specific face polish.
Type face brightness (base8 = pure white for dark, pure black for
light) and weight (normal) are baked directly into both theme files'
face-override blocks — no runtime override needed."
  (mapc #'disable-theme custom-enabled-themes)
  (load-theme my/current-theme t)
  (if (eq my/current-theme my/dark-theme)
      (my/apply-alabaster-tweaks)
    (my/clear-alabaster-tweaks)))

;; At daemon startup, not on the first GUI frame: there it would
;; leave the `emacsclient -c' frame blank until it finishes.
(add-hook 'window-setup-hook #'my/load-current-theme)

(defun my/toggle-theme ()
  "Swap between dark and light alabaster."
  (interactive)
  (setq my/current-theme
        (if (eq my/current-theme my/dark-theme)
            my/light-theme
          my/dark-theme))
  (my/load-current-theme)
  (message "Theme: %s" my/current-theme))

;; Wait on `config-evil', not `general': `my/leader' is defined in
;; general's `:config', which runs after its eval-after-load fires.
(with-eval-after-load 'config-evil
  (when (fboundp 'my/leader)
    (my/leader "tt" '(my/toggle-theme :which-key "theme (dark/light)"))))

;; --- popups ---
;; Slot 1; ghostel/dired popups use slot 0.  `SPC w k' (config-evil)
;; closes them all.
(add-to-list 'display-buffer-alist
             '((or (derived-mode . help-mode)
                   (derived-mode . helpful-mode)
                   (derived-mode . apropos-mode)
                   (derived-mode . debugger-mode)
                   "\\`\\*\\(Warnings\\|Backtrace\\|Compile-Log\\|Async-native-compile-log\\|lsp-help\\)\\*\\'")
               (display-buffer-in-side-window)
               (side . bottom)
               (slot . 1)
               (window-height . 0.3)))

(defun my/popup-close-all ()
  "Close every side window and stray help-style window in the frame."
  (interactive)
  (dolist (win (window-list nil 'no-minibuf))
    (when (and (window-live-p win)
               (or (window-parameter win 'window-side)
                   (with-current-buffer (window-buffer win)
                     (derived-mode-p 'help-mode 'helpful-mode
                                     'apropos-mode 'debugger-mode))))
      (when (window-deletable-p win)
        (delete-window win)))))

;; Dividers only while a bottom popup exists: left on, the mode also
;; draws a line under a sole full-frame window.
(setq window-divider-default-places 'bottom-only
      window-divider-default-bottom-width 2)
(defun my/window-divider-sync (&rest _)
  "Enable window dividers only while a bottom side window is shown."
  (let ((want (seq-some (lambda (w)
                          (eq (window-parameter w 'window-side) 'bottom))
                        (window-list nil 'no-minibuf))))
    (unless (eq (bound-and-true-p window-divider-mode) want)
      (window-divider-mode (if want 1 -1)))))
(add-hook 'window-configuration-change-hook #'my/window-divider-sync)

(use-package pulsar
  :hook (after-init . pulsar-global-mode)
  :config
  ;; Resolve aliases once below, not on every buffer's mode enable:
  ;; each resolve walks every symbol in emacs.
  (setq pulsar-resolve-pulse-function-aliases nil
        pulsar-pulse t
        pulsar-delay 0.04
        pulsar-iterations 3
        pulsar-face 'pulsar-yellow
        pulsar-region-face 'pulsar-yellow)
  (dolist (cmd '(evil-scroll-up evil-scroll-down
                 evil-scroll-page-up evil-scroll-page-down
                 evil-window-up evil-window-down
                 evil-window-left evil-window-right
                 evil-goto-line evil-goto-first-line
                 evil-search-next evil-search-previous
                 windmove-up windmove-down
                 windmove-left windmove-right
                 avy-goto-word-1 avy-goto-line avy-goto-char-timer))
    (add-to-list 'pulsar-pulse-functions cmd))
  (pulsar-resolve-function-aliases))

;; Test the FRAME passed in: a bare `(display-graphic-p)' consults the
;; daemon's TTY frame and is never true.
(defun my/set-font-when-graphical (&optional frame)
  (let ((target (or frame (selected-frame))))
    (when (display-graphic-p target)
      (set-face-attribute 'default nil
                          :family "ComicShannsMono Nerd Font Mono"
                          :height 140)
      (remove-hook 'after-make-frame-functions
                   #'my/set-font-when-graphical))))
(add-hook 'window-setup-hook        #'my/set-font-when-graphical)
(add-hook 'after-make-frame-functions #'my/set-font-when-graphical)

(setq browse-url-browser-function 'browse-url-default-browser)

;; Called by the Hammerspoon hotkey (Ctrl+Shift+Space) and
;; EmacsClient.app.
(defun my/raise-or-make-frame ()
  "Focus an existing graphical frame, or create one if none exist.
Intended to be called via `emacsclient --eval' from a global hotkey or
.app launcher.  TTY frames (e.g. the daemon's F1) are ignored.

Hardened against the \"blank black box\" symptom on macOS:
  - If the existing GUI frame is iconified, un-minimize it first.
  - The new-frame path explicitly switches to a known-good buffer
    (persisted file or *scratch*) BEFORE the frame appears, so the
    frame is never created with an internal/process buffer in its
    window slot.
  - A `(redisplay t)' forces a synchronous paint at the end of every
    path to defeat the Cocoa NSWindow-shown-before-NSView race."
  (let ((gui (seq-find #'display-graphic-p (frame-list))))
    (cond
     (gui
      (when (eq (frame-visible-p gui) 'icon)
        (make-frame-visible gui))
      (select-frame-set-input-focus gui)
      (raise-frame gui)
      (redisplay t))
     ;; From a timer: on emacs 31 + macOS, `make-frame' inside --eval
     ;; deadlocks the main event loop.
     (t
      (run-at-time
       0 nil
       (lambda ()
         (let ((target-buf nil))
           (when (fboundp 'my/session-lite-read)
             (let* ((snap (my/session-lite-read))
                    (file (and snap (plist-get snap :selected-file))))
               (when (and file (file-exists-p file) (file-readable-p file))
                 (let ((enable-local-variables nil))
                   (setq target-buf (find-file-noselect file))))))
           (unless (and target-buf (buffer-live-p target-buf))
             (setq target-buf (get-buffer-create "*scratch*")))
           (set-buffer target-buf)
           ;; Explicit window-system: bare make-frame from daemon = TTY.
           (let* ((gui-ws (cond ((eq system-type 'darwin) 'ns)
                                ((getenv "WAYLAND_DISPLAY") 'pgtk)
                                (t 'x)))
                  (frame (make-frame `((window-system . ,gui-ws)))))
             (with-selected-frame frame
               (switch-to-buffer target-buf)
               ;; Launchers without LaunchServices activation (Tuna)
               ;; leave the new frame behind them.
               (when (fboundp 'ns-do-applescript)
                 (ignore-errors (ns-do-applescript "activate"))))
             (select-frame-set-input-focus frame)
             (raise-frame frame)
             (redisplay t)))))
      ;; Return t so the --eval caller returns at once.
      t))))

(provide 'config-ui)
;;; config-ui.el ends here
