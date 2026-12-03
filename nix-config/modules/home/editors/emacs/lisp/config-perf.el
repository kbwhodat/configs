;;; config-perf.el --- Persistence + cheap built-ins + idle preload -*- lexical-binding: t; -*-
;;; Commentary:
;; Cheap built-in modes, plus idle preload of heavy packages.
;;; Code:

(save-place-mode 1)

;; Serialized on every save, so keep it small.
(setq recentf-max-saved-items 200
      ;; before the mode: enabling it is what runs the cleanup
      recentf-auto-cleanup 'never)
(recentf-mode 1)

;; --- redisplay / scroll ---

(setq redisplay-skip-fontification-on-input t)

(setq jit-lock-defer-time nil)

(setq fast-but-imprecise-scrolling t)

(setq scroll-conservatively 20)

(setq scroll-margin 8)

(setq read-extended-command-predicate #'command-completion-default-include-p)

(setq lazy-highlight-initial-delay 0)

;; --- so-long, gcmh, vc ---

(global-so-long-mode 1)

;; 64 MiB, not 1 GiB: the larger threshold caused swap pressure.
(use-package gcmh
  :hook (after-init . gcmh-mode)
  :init
  (setq gcmh-idle-delay 'auto
        gcmh-auto-idle-delay-factor 10
        gcmh-high-cons-threshold (* 64 1024 1024)))

;; Git only: each backend is a stat() per open.  jj goes via majutsu.
(setq vc-handled-backends '(Git)
      ;; the modeline reads .git/HEAD itself; skip vc's two git calls
      vc-display-status nil)

;; --- subprocess / flymake ---

(setq process-adaptive-read-buffering nil)

;; 1 s, not 0.5: a short pause should not start LSP diagnostics.
(with-eval-after-load 'flymake
  (setq flymake-no-changes-timeout 1.0))

;; --- misc ---

(setq auto-revert-avoid-polling t)

(setq vc-follow-symlinks t)

(setq large-file-warning-threshold (* 100 1024 1024))

;; --- auto-save ---
;; No `file~' backups; `#file#' auto-saves go to backups/.
(let ((backup-dir (expand-file-name "backups/" user-emacs-directory)))
  (unless (file-directory-p backup-dir) (make-directory backup-dir t))
  (setq make-backup-files              nil
        backup-directory-alist         `(("." . ,backup-dir))
        auto-save-file-name-transforms `((".*" ,backup-dir t))))

;; 60 s, not 30: every modified buffer is written on each tick.
(setq auto-save-visited-interval 60)
(auto-save-visited-mode 1)

;; SPC w u / SPC w r, bound in config-evil.el.
(winner-mode 1)

;; --- tramp ---
(with-eval-after-load 'tramp
  (setq tramp-default-method "ssh"
        tramp-verbose 1
        tramp-use-ssh-controlmaster-options nil  ; honor ~/.ssh/config
        tramp-completion-reread-directory-timeout nil
        remote-file-name-inhibit-cache nil)
  (setq vc-ignore-dir-regexp
        (format "%s\\|%s" vc-ignore-dir-regexp tramp-file-name-regexp)))

;; --- idle preload ---
;; lsp-mode/lsp-ui are absent on purpose: config-ide.el loads them
;; with `:demand t' (on idle they lost the race with an early open).

(defvar my/idle-preload-packages
  '(consult
    ghostel
    ;; Keep in sync with `lsp-client-packages' in config-ide.el.
    lsp-go lsp-nix lsp-clangd lsp-pyright lsp-ruff
    org
    magit majutsu)
  "Heavy packages to pre-load on idle so first-use is not laggy.
Order matters — earliest entries get loaded soonest.
Loaded on demand instead (saves RAM and idle CPU):
  - notdeft   (Xapian native binding — rarely-searched notes)")

(defun my/idle-preload-next ()
  "Pop one package off `my/idle-preload-packages' and require it.
Schedules the next pop after another short idle period so heavy
loads spread across idle slices instead of one freeze."
  (when my/idle-preload-packages
    (let ((pkg (pop my/idle-preload-packages)))
      (require pkg nil 'noerror)
      (run-with-idle-timer 0.5 nil #'my/idle-preload-next))))

;; In daemon mode this fires when the first emacsclient frame attaches.
(add-hook 'window-setup-hook
          (lambda ()
            (run-with-idle-timer 2 nil #'my/idle-preload-next)))

;; --- deferred restart ---
;; The flag is dropped by a rebuild run from a shell inside this daemon.
(defun my/check-restart-pending ()
  "Notify once if a nix rebuild deferred the daemon restart."
  (let ((flag (expand-file-name ".restart-pending" user-emacs-directory)))
    (when (file-exists-p flag)
      (delete-file flag)
      (message "nix: new generation on disk — SPC q to restart emacs into it"))))
(run-with-idle-timer 5 t #'my/check-restart-pending)

(provide 'config-perf)
;;; config-perf.el ends here
