;;; config-files.el --- Oil/netrw-style bottom-popup dired -*- lexical-binding: t; -*-
;;; Commentary:
;; `-' from any buffer → bottom 40% dired popup of file's dir.
;; `-' in dired → up one.  RET on dir → navigate.  RET on file →
;; open in source window + close popup.  `/' = vim search (evil).
;;; Code:

;; Route dired buffers to a bottom 40% side window.  Match by mode
;; (dired buffer names are the directory path, not `*Dired*').
(add-to-list 'display-buffer-alist
             '((lambda (buf _action)
                 (with-current-buffer buf
                   (derived-mode-p 'dired-mode)))
               (display-buffer-in-side-window)
               (side . bottom)
               (slot . 0)
               (window-height . 0.4)
               (window-parameters . ((no-other-window . nil)))))

;; Directories in bold so they stand out from files at a glance.  A
;; face spec (not `set-face-attribute') so it survives the theme toggle.
(custom-set-faces '(dired-directory ((t (:weight bold)))))

(defvar my/dired-popup-source-window nil
  "Window that triggered the dired popup — RET on a file opens there.")

(defun my/dired-jump-or-up ()
  "`-' from a buffer: pop dired; from dired: go up."
  (interactive)
  (cond
   ((derived-mode-p 'dired-mode) (dired-up-directory))
   (t (setq my/dired-popup-source-window (selected-window))
      (dired-jump))))

(defun my/dired-find-file-routing ()
  "RET: dir → navigate in popup; file → open in source window + close popup."
  (interactive)
  (let ((file (ignore-errors (dired-get-file-for-visit))))
    (cond
     ((and file (file-directory-p file)) (dired-find-file))
     (file
      (let* ((dired-win (selected-window))
             (source (and (window-live-p my/dired-popup-source-window)
                          (not (eq my/dired-popup-source-window dired-win))
                          (not (window-parameter
                                my/dired-popup-source-window 'window-side))
                          my/dired-popup-source-window))
             (target (or source
                         (seq-find (lambda (w)
                                     (and (not (eq w dired-win))
                                          (not (window-parameter w 'window-side))))
                                   (window-list)))))
        (if target (progn (select-window target) (find-file file))
          (find-file file))
        (when (and (window-live-p dired-win)
                   (window-parameter dired-win 'window-side))
          (delete-window dired-win))
        (setq my/dired-popup-source-window nil)))
     (t (dired-find-file)))))

(with-eval-after-load 'evil
  (define-key evil-normal-state-map (kbd "-") #'my/dired-jump-or-up)
  (define-key evil-motion-state-map (kbd "-") #'my/dired-jump-or-up))

(defun my/dired-create-file (filename)
  "Touch a new empty FILENAME in the current dired dir (netrw-style `%')."
  (interactive "sNew file name: ")
  (let ((path (expand-file-name filename (dired-current-directory))))
    (when (file-exists-p path) (user-error "File already exists: %s" path))
    (with-temp-file path)
    (revert-buffer)
    (dired-goto-file path)))

(defun my/dired-delete-selection (beg end)
  "Delete every file and directory on the selected lines (oil-style).
Asks once, listing them, before anything is removed."
  (interactive "r")
  (evil-exit-visual-state)
  (dired-unmark-all-marks)
  (dired-mark-files-in-region beg end)
  (unwind-protect (dired-do-delete)
    (dired-unmark-all-marks)))

;; --- Undo for dired deletes (oil-style `u') --------------------------
;; A dired delete moves the files into a holding folder instead of
;; removing them, so `u' can put them back.  The folder is emptied each
;; time emacs starts: until then a delete frees no disk space, after
;; that it is permanent.  Deletes made anywhere else are untouched.
(defvar my/dired-undo-dir
  (expand-file-name "emacs/dired-undo/"
                    (or (getenv "XDG_CACHE_HOME") "~/.cache"))
  "Holding folder for files deleted in dired during this session.")

(defvar my/dired-undo-stack nil
  "Deletes that can be undone, newest first.
Each is a list of (ORIGINAL . HELD) file-name pairs.")

(defvar my/dired-undo--batch nil
  "Non-nil while a dired delete is running: (PAIRS...) collected so far.")

(defun my/dired-undo--delete-file (orig file &rest args)
  "Around `dired-delete-file': hold FILE for undo instead of removing it."
  (if (not (and my/dired-undo--batch (not (file-remote-p file))))
      (apply orig file args)
    (let* ((slot (expand-file-name
                  (format "%s-%d/" (format-time-string "%Y%m%dT%H%M%S")
                          (length (car my/dired-undo--batch)))
                  my/dired-undo-dir))
           (held (expand-file-name (file-name-nondirectory
                                    (directory-file-name file))
                                   slot)))
      (make-directory slot t)
      (rename-file file held)
      (push (cons (directory-file-name (expand-file-name file)) held)
            (car my/dired-undo--batch)))))
(advice-add 'dired-delete-file :around #'my/dired-undo--delete-file)

(defun my/dired-undo--collect (orig &rest args)
  "Around `dired-internal-do-deletions': record one undoable delete."
  (let ((my/dired-undo--batch (list nil)))
    (unwind-protect (apply orig args)
      (when (car my/dired-undo--batch)
        (push (car my/dired-undo--batch) my/dired-undo-stack)))))
(advice-add 'dired-internal-do-deletions :around #'my/dired-undo--collect)

(defun my/dired-undo-delete ()
  "Put back the files removed by the most recent dired delete."
  (interactive)
  (let ((batch (pop my/dired-undo-stack)) (n 0))
    (unless batch (user-error "No dired delete to undo"))
    (dolist (pair batch)
      (if (file-exists-p (car pair))
          (message "Not restored, something is there now: %s" (car pair))
        (make-directory (file-name-directory (car pair)) t)
        (rename-file (cdr pair) (car pair))
        (ignore-errors (delete-directory (file-name-directory (cdr pair))))
        (setq n (1+ n))))
    (when (derived-mode-p 'dired-mode) (revert-buffer))
    (message "Restored %d of %d" n (length batch))))

;; empty the holding folder left by the previous session
(run-with-idle-timer
 30 nil (lambda ()
          (unless my/dired-undo-stack
            (delete-directory my/dired-undo-dir t))))

(defun my/dired-close-popup ()
  "Close the dired side window (or quit-window if not one)."
  (interactive)
  (if (window-parameter (selected-window) 'window-side)
      (delete-window) (quit-window)))

;; netrw/oil keymap inside dired buffers — no need to learn dired defaults.
;; Named function so it can be applied TWICE: once when dired loads,
;; and again after evil-collection sets up its dired bindings —
;; evil-collection initializes on an idle timer AFTER our
;; with-eval-after-load registration, so its bindings land later and
;; were clobbering ours (observed: RET reverted to stock
;; `dired-find-file', opening files INSIDE the popup instead of
;; routing them to the main window).
(defun my/dired-evil-keys ()
  "Apply the netrw-style dired keymap (idempotent)."
  (define-key dired-mode-map (kbd "RET") #'my/dired-find-file-routing)
  (with-eval-after-load 'evil
    (evil-define-key 'normal dired-mode-map
      (kbd "RET") #'my/dired-find-file-routing
      (kbd "l")   #'my/dired-find-file-routing
      (kbd "-")   #'my/dired-jump-or-up
      (kbd "h")   #'my/dired-jump-or-up
      (kbd "R")   #'dired-do-rename
      (kbd "D")   #'dired-do-delete
      (kbd "c")   #'dired-do-copy
      (kbd "+")   #'dired-create-directory
      (kbd "d")   #'dired-create-directory     ; netrw mkdir
      (kbd "%")   #'my/dired-create-file       ; netrw new file
      (kbd "gh")  #'dired-hide-dotfiles
      (kbd "gr")  #'revert-buffer
      (kbd "u")   #'my/dired-undo-delete      ; undo the last delete (shadows unmark; `U' unmarks all)
      (kbd "gs")  #'dired-sort-toggle-or-edit
      (kbd "t")   #'my/ghostel-cd-here        ; terminal in THIS dir (shadows toggle-marks)
      (kbd "q")   #'my/dired-close-popup
      (kbd "?")   #'describe-mode)
    ;; V + j/k to select entries, then d: delete them all
    (evil-define-key 'visual dired-mode-map
      (kbd "d")   #'my/dired-delete-selection
      (kbd "D")   #'my/dired-delete-selection)))

(with-eval-after-load 'dired
  (my/dired-evil-keys))

;; Re-assert after evil-collection's dired setup (it runs later and
;; would otherwise win the last-write race).
(with-eval-after-load 'evil-collection
  (add-hook 'evil-collection-setup-hook
            (lambda (mode &rest _)
              (when (eq mode 'dired)
                (my/dired-evil-keys)))))

;; Keep listings current.  A dired buffer is reused, not re-read, so a
;; file created elsewhere (the terminal) did not show up.  Re-read when
;; a directory is visited again, and watch it while it is open (file
;; notifications, no polling); quiet, so no "Reverting buffer" chatter.
(setq dired-auto-revert-buffer t
      auto-revert-verbose nil)
(add-hook 'dired-mode-hook #'auto-revert-mode)

;; `dired-hide-dotfiles' = alias for dired-x's `dired-omit-mode'.
(with-eval-after-load 'dired
  (require 'dired-x)
  (setq dired-omit-files "\\`[.][^.]")
  (defalias 'dired-hide-dotfiles #'dired-omit-mode))

(provide 'config-files)
;;; config-files.el ends here
