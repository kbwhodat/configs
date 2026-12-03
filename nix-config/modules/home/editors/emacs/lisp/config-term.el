;;; config-term.el --- Terminal (ghostel) -*- lexical-binding: t; -*-
;;; Commentary:
;; Ghostel terminal: one shared terminal in a bottom side window.
;;; Code:

(defvar ghostel-buffer-name)

(defvar my/ghostel-fullscreen-window-configuration nil
  "Window configuration saved before entering ghostel fullscreen.")

(defun my/ghostel-buffer-p (&optional buffer)
  "Return non-nil when BUFFER is a ghostel buffer."
  (string-match-p "\\`\\*ghostel" (buffer-name (or buffer (current-buffer)))))

(defun my/ghostel--buffers ()
  "Return all live ghostel buffers."
  (seq-filter #'my/ghostel-buffer-p (buffer-list)))

(defun my/ghostel--buffer ()
  "Return the primary ghostel buffer, if one exists."
  (or (get-buffer "*ghostel*")
      (car (my/ghostel--buffers))))

(defun my/ghostel--main-window ()
  "Return a non-side window in the selected frame."
  (or (seq-find (lambda (win)
                  (not (window-parameter win 'window-side)))
                (window-list nil 'no-minibuf nil))
      (selected-window)))

;; `my/ghostel-fullscreen' and `my/ghostel-new' bypass this rule.
(add-to-list 'display-buffer-alist
             '("\\*ghostel.*\\*"
               (display-buffer-in-side-window)
               (side . bottom)
               (slot . 0)
               (window-height . 0.4)
               (window-parameters . ((no-other-window . nil)))))

(defun my/ghostel-toggle ()
  "Toggle the bottom half-screen ghostel.
Visible → hide.  Hidden but exists → show.  Doesn't exist → create.
Fullscreened (via `my/ghostel-fullscreen') → restore the saved layout
and hide — a bare `delete-window' would error with \"Attempt to delete
... sole ordinary window\" since fullscreen makes ghostel the only
window in the frame."
  (interactive)
  (let ((buf (my/ghostel--buffer)))
    (cond
     ((and buf (get-buffer-window buf))
      (let ((win (get-buffer-window buf)))
        (cond
         ((and my/ghostel-fullscreen-window-configuration
               (not (window-parameter win 'window-side)))
          (let ((config my/ghostel-fullscreen-window-configuration))
            (setq my/ghostel-fullscreen-window-configuration nil)
            (set-window-configuration config))
          (when-let* ((w (get-buffer-window buf)))
            (when (window-deletable-p w) (delete-window w))))
         ((not (window-deletable-p win))
          (switch-to-buffer (other-buffer buf)))
         (t
          (delete-window win)))))
     (buf
      (select-window (display-buffer buf)))
     (t
      (ghostel)
      (when-let ((win (get-buffer-window (my/ghostel--buffer) t)))
        (select-window win))))))

(defun my/ghostel-fullscreen ()
  "Toggle ghostel as the only visible window in the frame.
The first call saves the current window layout, including splits.  The
next call restores that layout.  Existing ghostel side windows are moved
out of the side-window layout before fullscreening."
  (interactive)
  (unless (my/ghostel-buffer-p)
    (user-error "SPC o f only works from a ghostel buffer"))
  (if my/ghostel-fullscreen-window-configuration
      (let ((config my/ghostel-fullscreen-window-configuration))
        (setq my/ghostel-fullscreen-window-configuration nil)
        (set-window-configuration config))
    (let ((buf (current-buffer))
          (display-buffer-alist nil))
      (setq my/ghostel-fullscreen-window-configuration
            (current-window-configuration))
      (when (buffer-live-p buf)
        (dolist (win (get-buffer-window-list buf nil t))
          (when (window-deletable-p win)
            (delete-window win))))
      (select-window (my/ghostel--main-window))
      (delete-other-windows)
      (if (buffer-live-p buf)
          (switch-to-buffer buf)
        (ghostel)))))

(defun my/ghostel-kill-buffers ()
  "Force-kill all ghostel buffers and delete their windows."
  (interactive)
  (setq my/ghostel-fullscreen-window-configuration nil)
  (dolist (buf (my/ghostel--buffers))
    (dolist (win (get-buffer-window-list buf nil t))
      (when (window-deletable-p win)
        (delete-window win)))
    (when (buffer-live-p buf)
      (with-current-buffer buf
        (set-buffer-modified-p nil)
        (when-let ((proc (get-buffer-process buf)))
          (set-process-query-on-exit-flag proc nil)))
      (let ((kill-buffer-query-functions nil)
            (kill-buffer-hook nil))
        (kill-buffer buf)))))

(defun my/ghostel-new ()
  "Open a FRESH, independently-named ghostel in the current window.
Use after `SPC \\\\' / `SPC -' to get two parallel shells, tmux-pane style."
  (interactive)
  (let ((ghostel-buffer-name (generate-new-buffer-name "*ghostel*"))
        (display-buffer-alist nil))
    (ghostel)))

(defun my/ghostel-cd-here ()
  "Show the bottom ghostel and cd it to the directory at hand.
From dired: the listed directory.  From a file buffer: its directory.
Reuses the ONE existing terminal (sends `cd' into its pty — same
mechanism as `my/ghostel-run-command') rather than spawning per-dir
shells.  A C-u is sent first so half-typed prompt input can't
concatenate with the cd.  Caveat: types into whatever is running in
the terminal foreground."
  (interactive)
  (let ((dir (expand-file-name
              (if (derived-mode-p 'dired-mode)
                  (dired-current-directory)
                default-directory)))
        (buf (my/ghostel--buffer)))
    (cond
     ((and buf (get-buffer-window buf))
      (select-window (get-buffer-window buf)))
     (buf
      (select-window (display-buffer buf)))
     (t
      (ghostel)
      (when-let* ((win (get-buffer-window (my/ghostel--buffer) t)))
        (select-window win))))
    (when-let* ((b (my/ghostel--buffer))
                (proc (get-buffer-process b)))
      (process-send-string
       proc (concat "\C-u" "cd " (shell-quote-argument dir) "\n")))))

(defun my/ghostel-run-command (command)
  "Open/focus ghostel and run shell COMMAND."
  (interactive (list (read-shell-command "Run in ghostel: ")))
  (unless (string= command "")
    (let* ((project (project-current nil))
           (default-directory
            (if project (project-root project) default-directory)))
      (my/ghostel-toggle)
      (when-let* ((buf (my/ghostel--buffer))
                  (proc (get-buffer-process buf)))
        (process-send-string proc (concat command "\n"))))))

(use-package ghostel
  :defer t
  :commands (ghostel ghostel-project ghostel-other
             my/ghostel-toggle my/ghostel-fullscreen my/ghostel-new
             my/ghostel-kill-buffers my/ghostel-run-command)
  :init
  ;; The nix derivation (emacs.nix) installs the prebuilt module.
  (setq ghostel-module-auto-install nil)
  ;; Set before ghostel loads, when the semi-char keymap is built.
  ;; C-c, C-x and C-u are left out so they reach the shell.
  (setq ghostel-keymap-exceptions
        '("M-x" "M-:" "C-h" "C-\\" "M-SPC"))
  ;; `ghostel-kitty-graphics-mediums' stays nil: other mediums only
  ;; widen the attack surface.
  :config
  ;; In case the keymap was built before :init ran.
  (when (fboundp 'ghostel--rebuild-semi-char-keymap)
    (ghostel--rebuild-semi-char-keymap))
  :init
  (with-eval-after-load 'general
    (when (fboundp 'my/leader)
      (my/leader
        "o"  '(:ignore t :which-key "open")
        "ot" '(my/ghostel-toggle     :which-key "ghostel (half/toggle)")
        "of" '(my/ghostel-fullscreen :which-key "ghostel (fullscreen)")
        "od" '(my/ghostel-kill-buffers :which-key "ghostel (kill)")
        "on" '(my/ghostel-new        :which-key "ghostel (new shell)")))))

;; Without evil-ghostel, evil eats readline keys (`.', C-k, C-u, C-d).
;; ESC: TUIs receive it; at a prompt it enters normal state.
;; Source-only install (emacs.nix postInstall): the nix build sandbox
;; has no evil to compile against.
(use-package evil-ghostel
  :after (ghostel evil)
  :hook (ghostel-mode . evil-ghostel-mode)
  :config
  ;; Insert-state map only, so ghostel's C-c prefix (C-c C-c, C-c C-l)
  ;; stays intact in other states.
  (evil-define-key* 'insert evil-ghostel-mode-map
                    (kbd "C-c") #'ghostel-send-C-c))

;; --- editor requests ---
;; `:wq' hands the text back, `:q!' abandons it.
;; EDITOR=emacsclient is set in modules/home/shell/zsh.nix, not here:
;; zsh sets EDITOR at startup and would override it.

(defvar-local my/editor-request--terminal nil
  "The terminal buffer this file was opened from, to return to.")

(defun my/editor-request-window (buffer)
  "Show BUFFER, a file some terminal command wants opened.
Opened from the terminal popup, the popup is hidden so the file has the
frame to itself; `my/editor-request--return' brings it back."
  (let* ((win (selected-window))
         (term (and (my/ghostel-buffer-p (window-buffer win))
                    (window-buffer win))))
    (when (window-parameter win 'window-side)
      (select-window (my/ghostel--main-window))
      (when (and term (window-deletable-p win))
        (delete-window win)))
    (switch-to-buffer buffer)
    (when term
      (setq my/editor-request--terminal term)
      (add-hook 'kill-buffer-hook #'my/editor-request--return nil t))))
(setq server-window #'my/editor-request-window)

(defun my/editor-request--return ()
  "Leaving a file opened from the terminal: show and focus the terminal.
Runs when the file is finished (`:wq' on an editor request) or killed."
  (when-let* ((term my/editor-request--terminal)
              ((buffer-live-p term)))
    (setq my/editor-request--terminal nil)
    ;; after the kill has finished rearranging windows
    (run-at-time 0 nil
                 (lambda ()
                   (when (buffer-live-p term)
                     (select-window (or (get-buffer-window term)
                                        (display-buffer term))))))))
(add-hook 'server-done-hook #'my/editor-request--return)

(defun my/editor-request-private ()
  "Keep an editor-request buffer off disk and out of every history.
It is often a secret (a decrypted vault) and always a temp file.
Only when a command is WAITING for the file: `vim FILE' in the
terminal (emacsclient -n) is an ordinary file and stays ordinary."
  (when (and buffer-file-name server-buffer-clients)
    (auto-save-mode -1)
    (setq-local auto-save-visited-mode nil
                make-backup-files nil)
    (when (bound-and-true-p undo-fu-session-mode)
      (undo-fu-session-mode -1))
    (when (bound-and-true-p save-place-mode)
      (setq-local save-place-mode nil))
    (when (boundp 'recentf-list)
      (setq recentf-list (delete buffer-file-name recentf-list)))))
;; switch-hook, not visit-hook: the waiting client is set only by now
(add-hook 'server-switch-hook #'my/editor-request-private)

(defun my/editor-request-file-p (file)
  "Non-nil when FILE is open because a terminal command asked for it."
  (when-let* ((buffer (get-file-buffer file)))
    (buffer-local-value 'server-buffer-clients buffer)))
;; saving re-adds a file to the recent list; keep these out
(with-eval-after-load 'recentf
  (add-to-list 'recentf-exclude #'my/editor-request-file-p))

(provide 'config-term)
;;; config-term.el ends here
