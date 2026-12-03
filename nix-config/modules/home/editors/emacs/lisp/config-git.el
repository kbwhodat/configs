;;; config-git.el --- Magit (git) + Majutsu (jj) -*- lexical-binding: t; -*-
;;; Commentary:
;; `SPC g s' is magit, in jj repos too (colocated); `SPC g j' is jj.
;;; Code:

(use-package magit
  :defer t
  :commands (magit-status magit-dispatch magit-file-dispatch
             magit-show-commit magit-log-buffer-file)
  :init
  ;; Full frame; `q' restores the previous window layout.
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
        "gb" '(my/blame-mode          :which-key "blame (toggle)")
        "gl" '(magit-log-buffer-file  :which-key "log")))))

;; `]c' / `[c' jump between changes.
(use-package diff-hl
  :hook ((after-init . global-diff-hl-mode)
         (magit-post-refresh . diff-hl-magit-post-refresh))
  :config
  ;; The face background fills the fringe: clear it for a thin line.
  (define-fringe-bitmap 'my/diff-hl-bar [224] nil nil '(center repeated))
  (setq diff-hl-fringe-bmp-function (lambda (&rest _) 'my/diff-hl-bar)
        diff-hl-draw-borders nil)
  (dolist (face '(diff-hl-insert diff-hl-change diff-hl-delete))
    (set-face-background face 'unspecified))
  :init
  (with-eval-after-load 'evil
    (evil-define-key* 'normal 'global
      (kbd "]c") #'diff-hl-next-hunk
      (kbd "[c") #'diff-hl-previous-hunk))
  (with-eval-after-load 'general
    (when (fboundp 'my/leader)
      (my/leader
        "gr" '(diff-hl-revert-hunk :which-key "revert change at point")))))

;; --- Inline blame ---
;; One `git blame' call (magit's blame runs ~20 git commands first).
;; `SPC g b' toggles; while on, RET shows the line's commit, q turns off.
(defvar-local my/blame--overlays nil)

(defun my/blame--lines ()
  "Return a list of (HASH AUTHOR DATE), one per line of the buffer.
Blames the buffer's text, so unsaved edits line up."
  (let ((file (or buffer-file-name (user-error "Not visiting a file")))
        (src (current-buffer))
        (info (make-hash-table :test 'equal))
        hash lines)
    (with-temp-buffer
      (let ((out (current-buffer)))
        (unless (eq 0 (with-current-buffer src
                        (call-process-region nil nil "git" nil out nil
                                             "blame" "--porcelain" "-w"
                                             "--contents" "-" "--" file)))
          (goto-char (point-min))
          (user-error "%s" (buffer-substring (point) (line-end-position)))))
      (goto-char (point-min))
      (while (not (eobp))
        (cond
         ((looking-at "\\([0-9a-f]\\{40\\}\\) [0-9]+ [0-9]+")
          (setq hash (match-string 1))
          (push hash lines))
         ((looking-at "author \\(.*\\)")
          (puthash hash (list (match-string 1)) info))
         ((looking-at "author-time \\([0-9]+\\)")
          (nconc (gethash hash info)
                 (list (format-time-string
                        "%Y-%m-%d" (string-to-number (match-string 1)))))))
        (forward-line 1)))
    (mapcar (lambda (h) (cons h (gethash h info))) (nreverse lines))))

(defun my/blame--clear ()
  (mapc #'delete-overlay my/blame--overlays)
  (setq my/blame--overlays nil))

(defun my/blame--show ()
  "Put author and date left of the first line of each changed block."
  (let ((blank (concat (make-string 22 ?\s) "\u2502 "))
        prev)
    (save-excursion
      (save-restriction
        (widen)
        (goto-char (point-min))
        (pcase-dolist (`(,hash ,author ,date) (my/blame--lines))
          (let ((ov (make-overlay (point) (point))))
            (overlay-put ov 'my/blame-hash hash)
            (overlay-put
             ov 'before-string
             (propertize
              (if (equal hash prev)
                  blank
                (format "%s %-11s\u2502 " date
                        (if (string-match-p "\\`0+\\'" hash)
                            "uncommitted"
                          (truncate-string-to-width author 11))))
              'face 'shadow))
            (push ov my/blame--overlays))
          (setq prev hash)
          (forward-line 1))))))

(defun my/blame-show-commit ()
  "Show the commit that last changed the current line."
  (interactive)
  (let ((hash (seq-some (lambda (ov) (overlay-get ov 'my/blame-hash))
                        (overlays-in (line-beginning-position)
                                     (line-beginning-position)))))
    (cond ((null hash) (user-error "No blame on this line"))
          ((string-match-p "\\`0+\\'" hash) (message "Not committed yet"))
          (t (magit-show-commit hash)))))

(define-minor-mode my/blame-mode
  "Show who last changed each line, at the left of the text."
  :lighter " blame"
  :keymap (make-sparse-keymap)
  (my/blame--clear)
  (when my/blame-mode
    (condition-case err
        (my/blame--show)
      (error (setq my/blame-mode nil)
             (message "%s" (error-message-string err)))))
  (when (fboundp 'evil-normalize-keymaps)
    (evil-normalize-keymaps)))

(with-eval-after-load 'evil
  (evil-define-key* 'normal my/blame-mode-map
    (kbd "RET") #'my/blame-show-commit
    "q" (lambda () (interactive) (my/blame-mode -1))))

(use-package majutsu
  :defer t
  :commands (majutsu-log majutsu-dispatch)
  :init
  (setq majutsu-display-buffer-function #'majutsu-display-buffer-fullframe-log-v1))

(provide 'config-git)
;;; config-git.el ends here
