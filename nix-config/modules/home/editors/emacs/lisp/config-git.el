;;; config-git.el --- Magit (git) + Majutsu (jj) -*- lexical-binding: t; -*-
;;; Commentary:
;; `SPC g s' is always magit, in jj repos too (they are colocated with
;; git, so magit works).  `SPC g j' opens the jj log (majutsu).  Both
;; open full-frame and `q' puts the previous window layout back.
;;; Code:

(use-package magit
  :defer t
  :commands (magit-status magit-dispatch magit-file-dispatch
             magit-blame magit-log-buffer-file)
  :init
  ;; Status takes the whole frame; quitting restores the layout it
  ;; replaced.  The default picks "some other window", which is how a
  ;; status buffer ends up rearranging splits.
  (setq magit-display-buffer-function #'magit-display-buffer-fullframe-status-v1
        magit-bury-buffer-function #'magit-restore-window-configuration)
  (with-eval-after-load 'general
    (when (fboundp 'my/leader)
      (my/leader
        "g"  '(:ignore t :which-key "git / jj")
        "gs" '(magit-status           :which-key "status (magit)")
        "gj" '(majutsu-log            :which-key "jj log")
        "gd" '(magit-dispatch         :which-key "dispatch")
        "gf" '(magit-file-dispatch    :which-key "file dispatch")
        "gb" '(magit-blame            :which-key "blame")
        "gl" '(magit-log-buffer-file  :which-key "log")))))

(use-package majutsu
  :defer t
  :commands (majutsu-log majutsu-dispatch)
  :init
  (setq majutsu-display-buffer-function #'majutsu-display-buffer-fullframe-log-v1))

(provide 'config-git)
;;; config-git.el ends here
