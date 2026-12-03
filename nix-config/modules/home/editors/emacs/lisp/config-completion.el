;;; config-completion.el --- Minibuffer completion stack -*- lexical-binding: t; -*-
;;; Commentary:
;; Vertico, orderless and marginalia load eagerly; consult is deferred.
;;; Code:

(use-package savehist
  :init (setq history-length 1000)
  :config (savehist-mode 1))

(use-package vertico
  :config
  (vertico-mode 1)
  ;; C-j/C-k move the selection; plain j/k type into the filter.
  (define-key vertico-map (kbd "C-j") #'vertico-next)
  (define-key vertico-map (kbd "C-k") #'vertico-previous))

;; No vertico-multiform: `unobtrusive' M-x showed one candidate.
;; No vertico-posframe: its child frame is orphaned on macOS Cmd-Tab.

(use-package orderless
  :config
  (setq completion-styles '(orderless basic)
        completion-category-defaults nil
        completion-category-overrides
        '((file (styles basic partial-completion)))))

(use-package marginalia
  :config (marginalia-mode 1))

;; C-u clears the input, C-w deletes the previous word.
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

;; --- Projects ---
;; flake.nix splits nix-config from ~/.config; .project marks any dir.
(setq project-vc-extra-root-markers '("flake.nix" ".jj" ".obsidian" ".project"))

;; No "current project" state: it is the project of the buffer shown.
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

;; Declared special: these are let-bound below, and the packages are
;; not loaded when this file is compiled, so the binding would be
;; lexical and silently ignored.
(defvar project-current-directory-override)
(defvar consult-project-buffer-sources)
(declare-function my/ghostel--main-window "config-term")

(defun my/project-switch (dir)
  "Switch to project DIR: its most recently used file buffer.
With nothing of that project open, pick a file in it instead.
Interactively, offers only the projects that have files open."
  (interactive (list (my/project-read-open)))
  ;; From the terminal or another popup, open in the main window.
  (when (window-parameter nil 'window-side)
    (select-window (my/ghostel--main-window)))
  (let* ((root (file-name-as-directory (expand-file-name dir)))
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

(defun my/project-remember-current ()
  "Add the project of the file just opened to the known-projects list."
  (when (and buffer-file-name
             (not (file-remote-p buffer-file-name))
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
         ;; by name: MRU order reshuffles on each switch (ping-pong)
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
             consult-imenu consult-yank-from-kill-ring)
  :init
  (setq save-interprogram-paste-before-kill t)
  (with-eval-after-load 'general
    (when (fboundp 'my/leader)
      (my/leader
        "s"  '(:ignore t :which-key "search")
        "ss" '(consult-line     :which-key "in-buffer")
        "si" '(consult-imenu    :which-key "function / symbol in file")
        "sg" '(consult-ripgrep  :which-key "ripgrep")
        "sb" '(consult-buffer   :which-key "buffers")
        "y"  '(consult-yank-from-kill-ring :which-key "paste from history"))
      ;; Bound here, not after 'project: SPC p must exist before
      ;; project.el loads.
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

;; --- embark ---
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

;; --- wgrep ---
;; SPC s g, C-. E (export), e or C-x C-q to edit, C-c C-c to apply.
(use-package wgrep
  :defer t
  :init (setq wgrep-auto-save-buffer t))

(provide 'config-completion)
;;; config-completion.el ends here
