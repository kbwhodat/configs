;;; config-completion.el --- Minibuffer completion stack -*- lexical-binding: t; -*-
;;; Commentary:
;; Vertico+orderless+marginalia eager (used at first M-x/find-file).
;; Consult deferred.  History length bumped from default 100 to 1000.
;;; Code:

(use-package savehist
  :init (setq history-length 1000)
  :config (savehist-mode 1))

(use-package vertico
  :config
  (vertico-mode 1)
  ;; Vim-style candidate movement while hands stay on home row.  The
  ;; minibuffer is non-modal by design (plain keys filter), so j/k
  ;; can't move the selection — C-j/C-k is the evil-community
  ;; convention.  C-n/C-p and arrows still work too.
  (define-key vertico-map (kbd "C-j") #'vertico-next)
  (define-key vertico-map (kbd "C-k") #'vertico-previous))

;; vertico-multiform extensions intentionally NOT loaded.  Earlier
;; configs had per-command and per-category overrides (M-x as
;; `unobtrusive', consult-grep as `buffer', find-file as `grid', etc.)
;; but the unobtrusive M-x in particular obscured the candidate list —
;; only one match visible at a time.  Plain vertico bottom-minibuffer
;; with full list is the consistent UX.
;;
;; If you ever want multiform back, add these requires (they must be
;; loaded BEFORE `(vertico-multiform-mode 1)' so symbols like `grid'
;; and `unobtrusive' resolve via `intern-soft' + `fboundp'):
;;   (require 'vertico-grid) (require 'vertico-buffer)
;;   (require 'vertico-unobtrusive) (require 'vertico-flat)
;;   (require 'vertico-multiform) (vertico-multiform-mode 1)

;; vertico-posframe removed — child-frame popup orphaned on macOS Cmd-Tab.


(use-package orderless
  :config
  (setq completion-styles '(orderless basic)
        completion-category-defaults nil
        completion-category-overrides
        '((file (styles basic partial-completion)))))

(use-package marginalia
  :config (marginalia-mode 1))

;; Shell-like minibuffer editing: C-u clears the prompt input, C-w deletes the
;; previous word/path component.  Useful when `find-file' starts in a long cwd.
(defun my/minibuffer-kill-input ()
  "Delete all editable text in the active minibuffer."
  (interactive)
  (delete-minibuffer-contents))

(dolist (map-symbol '(minibuffer-local-map
                      minibuffer-local-ns-map
                      minibuffer-local-completion-map
                      minibuffer-local-must-match-map
                      minibuffer-local-isearch-map
                      minibuffer-local-filename-completion-map
                      minibuffer-local-filename-must-match-map))
  (when (boundp map-symbol)
    (let ((map (symbol-value map-symbol)))
      (define-key map (kbd "C-u") #'my/minibuffer-kill-input)
      (define-key map (kbd "C-w") #'backward-kill-word))))

;; --- Projects: buffers grouped by where the file lives ---------------
;; A project is the nearest directory holding one of these markers (or
;; a git root).  flake.nix makes nix-config its own project instead of
;; all of ~/.config; .obsidian covers the notes vault (not a repo);
;; drop an empty .project file in any other folder to make it one.
(setq project-vc-extra-root-markers '("flake.nix" ".jj" ".obsidian" ".project"))

;; SPC p p: pick a project and you are IN it — back on the file you
;; last had open there.  There is no separate "current project" to set:
;; the project is always that of the buffer you are looking at, so
;; switching project means switching to one of its buffers.  Only a
;; project with nothing open yet asks for a file.
(defun my/project-file-buffer-p (buffer root)
  "Non-nil when BUFFER is a file (or session placeholder) of project ROOT."
  (when-let* ((file (or (buffer-file-name buffer)
                        (buffer-local-value 'my/session-lite--lazy-file buffer)))
              (pr (project-current nil (file-name-directory file))))
    (string= (file-name-as-directory (expand-file-name (project-root pr)))
             root)))

(defun my/project-open-roots ()
  "Roots of the projects that have a file open, most recently used
first.  Session-restore placeholders count as open."
  (let (roots)
    (dolist (b (buffer-list))
      (when-let* ((file (or (buffer-file-name b)
                            (buffer-local-value 'my/session-lite--lazy-file b)))
                  ((not (file-remote-p file)))
                  (pr (project-current nil (file-name-directory file))))
        (let ((root (abbreviate-file-name
                     (file-name-as-directory
                      (expand-file-name (project-root pr))))))
          (unless (member root roots) (push root roots)))))
    (nreverse roots)))

(defun my/project-read-open ()
  "Pick among the projects with files open; the one you are in is last.
With none open, fall back to every known project."
  (let* ((roots (my/project-open-roots))
         (here (when-let* ((pr (project-current)))
                 (abbreviate-file-name
                  (file-name-as-directory (expand-file-name (project-root pr)))))))
    (if (null roots)
        (project-prompt-project-dir)
      (when (member here roots)
        (setq roots (append (remove here roots) (list here))))
      (completing-read
       "Open project: "
       (lambda (string pred action)
         (if (eq action 'metadata)
             '(metadata (display-sort-function . identity)
                        (cycle-sort-function . identity))
           (complete-with-action action roots string pred)))
       nil t))))

(defun my/project-switch (dir)
  "Switch to project DIR: its most recently used file buffer.
With nothing of that project open, pick a file in it instead.
Interactively, offers only the projects that have files open."
  (interactive (list (my/project-read-open)))
  (let* ((root (file-name-as-directory (expand-file-name dir)))
         ;; `buffer-list' is most-recent-first
         (buffer (seq-find (lambda (b) (my/project-file-buffer-p b root))
                           (buffer-list))))
    (if buffer
        (switch-to-buffer buffer)
      (let ((project-current-directory-override root))
        (project-find-file)))))

(defun my/project-switch-any ()
  "Switch to any project you have ever worked in, open or not."
  (interactive)
  (my/project-switch (project-prompt-project-dir)))

;; SPC p b / SPC b b: the FILES open in this project, nothing else —
;; no *lsp-log*, no terminals, no recent-file or other-project groups.
;; SPC p B: every buffer of the project, logs and terminals included.
(defvar my/consult-source-project-file-buffer nil
  "Like `consult-source-project-buffer', limited to file buffers.
Session-restore placeholders count: they stand for files.")

(with-eval-after-load 'consult
  (setq my/consult-source-project-file-buffer
        (plist-put
         (copy-sequence consult-source-project-buffer)
         :items
         (lambda ()
           (when-let* ((root (consult--project-root)))
             ;; the buffer you are in is highlighted (it sorts last)
             (let ((current (window-buffer (or (minibuffer-selected-window)
                                               (selected-window)))))
               (consult--buffer-query
                :sort 'visibility
                :directory root
                :predicate (lambda (buf)
                             (or (buffer-file-name buf)
                                 (buffer-local-value 'my/session-lite--lazy-file buf)))
                :as (lambda (buf)
                      (let ((pair (consult--buffer-pair buf)))
                        (when (eq buf current)
                          (setcar pair (propertize (car pair) 'face 'warning)))
                        pair))))))))
  (setq consult-project-buffer-sources
        '(my/consult-source-project-file-buffer)))

(defun my/project-all-buffers ()
  "Pick from EVERY buffer of the project, including logs and terminals."
  (interactive)
  (let ((consult-project-buffer-sources '(consult-source-project-buffer)))
    (consult-project-buffer)))

;; Learn projects from use: opening any file adds its project to the
;; `SPC p p' list.  Nothing is predefined — the list is whatever you
;; have actually worked in.  `SPC p d' forgets one.
(defun my/project-remember-current ()
  "Add the project of the file just opened to the known-projects list."
  (when (and buffer-file-name
             (not (file-remote-p buffer-file-name))
             ;; build outputs and temp files are never places you work
             (not (string-prefix-p "/nix/store/" buffer-file-name))
             (not (file-in-directory-p buffer-file-name
                                       temporary-file-directory)))
    (when-let* ((pr (project-current)))
      (project-remember-project pr))))
(add-hook 'find-file-hook #'my/project-remember-current)

(defun my/file-buffers ()
  "File buffers (and unopened session placeholders) to cycle through.
Limited to the current project when the current buffer is in one."
  (let* ((pr (project-current))
         (root (and pr (expand-file-name (project-root pr)))))
    (seq-filter
     (lambda (b)
       (let ((file (or (buffer-file-name b)
                       (buffer-local-value 'my/session-lite--lazy-file b))))
         (and file
              (or (null root)
                  (string-prefix-p root (expand-file-name file))))))
     (buffer-list))))

(defun my/cycle-file-buffer (&optional reverse)
  "Switch to the next file buffer of the project (previous if REVERSE)."
  (let* ((current (current-buffer))
         ;; stable order (by name): `buffer-list' is MRU and reshuffles
         ;; on every switch, which would make next/prev ping-pong.
         (bufs (sort (my/file-buffers)
                     (lambda (a b) (string< (buffer-name a) (buffer-name b)))))
         (bufs (if reverse (reverse bufs) bufs))
         (next (or (cadr (memq current bufs)) (car bufs))))
    (cond
     ((null bufs)       (message "No file buffers here"))
     ((eq next current) (message "Only one file buffer here"))
     (t                 (switch-to-buffer next t)))))

(defun my/next-file-buffer ()
  "Switch to the next file buffer in the current project."
  (interactive)
  (my/cycle-file-buffer nil))

(defun my/previous-file-buffer ()
  "Switch to the previous file buffer in the current project."
  (interactive)
  (my/cycle-file-buffer t))

(use-package consult
  :defer t
  :commands (consult-line consult-ripgrep consult-buffer consult-project-buffer
             consult-imenu)
  :init
  (with-eval-after-load 'general
    (when (fboundp 'my/leader)
      (my/leader
        "s"  '(:ignore t :which-key "search")
        "ss" '(consult-line     :which-key "in-buffer")
        "si" '(consult-imenu    :which-key "function / symbol in file")
        "sg" '(consult-ripgrep  :which-key "ripgrep")
        "sb" '(consult-buffer   :which-key "buffers"))
      ;; These use the project of the current buffer; from a buffer
      ;; outside any project they ask which project you mean.
      ;; Bound unconditionally (all autoload).  These
      ;; used to sit inside `with-eval-after-load 'project', so SPC p
      ;; did not exist until something else happened to load project.el.
      (my/leader
        "p"  '(:ignore t :which-key "project")
        "pp" '(my/project-switch      :which-key "switch project (open)")
        "pP" '(my/project-switch-any  :which-key "switch project (any)")
        "pf" '(project-find-file      :which-key "find file")
        "pb" '(consult-project-buffer :which-key "file buffers")
        "pB" '(my/project-all-buffers :which-key "all buffers (logs, terminals)")
        "ps" '(consult-ripgrep        :which-key "ripgrep")
        "pd" '(project-forget-project :which-key "forget a project"))
      (my/leader
        "f"  '(:ignore t :which-key "files")
        "ff" '(find-file   :which-key "find file")
        "fs" '(save-buffer :which-key "save")
        "fr" '(recentf     :which-key "recent")
        "fd" '(dired       :which-key "dired")))))

;; --- embark: actions on completion candidates ----------------------
;; In any minibuffer (M-x, find-file, consult-*) press C-. for a menu
;; of actions on the candidate (kill, rename, copy-path, etc.).
;; embark-consult bridges consult results into embark — e.g. take a
;; consult-grep result list and embark-export to a wgrep buffer for
;; batch edit.
(use-package embark
  :defer t
  :bind (("C-." . embark-act)
         ("C-;" . embark-dwim)
         ("C-h B" . embark-bindings))
  :init
  (setq prefix-help-command #'embark-prefix-help-command))

(use-package embark-consult
  :after (embark consult)
  :hook (embark-collect-mode . consult-preview-at-point-mode))

;; --- wgrep: batch-edit consult-ripgrep results -----------------------
;; Flow:  SPC s g  →  results  →  C-. E  (embark-export to grep buffer)
;; →  e (or C-x C-q) to enter wgrep-mode  →  edit anywhere
;; →  C-c C-c to apply changes to every underlying file.
(use-package wgrep
  :defer t
  :init (setq wgrep-auto-save-buffer t))

(provide 'config-completion)
;;; config-completion.el ends here
