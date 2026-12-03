;;; config-ide.el --- Tree-sitter, lsp-mode, completion -*- lexical-binding: t; -*-
;;; Commentary:
;; Lean lsp-mode behind emacs-lsp-booster; grammars come from emacs.nix.
;;; Code:

;; --- Tree-sitter ---
(setq major-mode-remap-alist
      '((python-mode     . python-ts-mode)
        (sh-mode         . bash-ts-mode)
        (go-mode         . go-ts-mode)
        (js-mode         . js-ts-mode)
        (typescript-mode . typescript-ts-mode)
        (json-mode       . json-ts-mode)
        (yaml-mode       . yaml-ts-mode)
        (c-mode          . c-ts-mode)
        (c++-mode        . c++-ts-mode)))

(add-to-list 'auto-mode-alist '("\\.go\\'" . go-ts-mode))

;; Needs the tree-sitter-lua grammar (emacs.nix `with-grammars').
(add-to-list 'auto-mode-alist '("\\.lua\\'" . lua-ts-mode))

(use-package nix-ts-mode
  :mode "\\.nix\\'")

;; --- LSP ---
;; Hash tables, not plists: LSP_USE_PLISTS must be set when lsp-mode is
;; byte-compiled (preBuild in emacs.nix), and the nix build does not.
;; Attach on an idle timer, not in the mode hook: a cold attach blocks.
(defun my/lsp-attach-async (&optional pre-require)
  "Attach lsp to the current buffer on the next idle beat.
PRE-REQUIRE names a feature to load first (client registration,
e.g. `lsp-pyright')."
  (let ((buf (current-buffer)))
    (run-with-idle-timer
     0.5 nil
     (lambda ()
       (when (buffer-live-p buf)
         (with-current-buffer buf
           (when (and pre-require (symbolp pre-require))
             (require pre-require nil t))
           (ignore-errors (lsp))))))))

(use-package lsp-mode
  ;; python-ts-mode attaches from `lsp-pyright' below: its client must
  ;; be required first.  No bash-ls: the Node server is too heavy.
  :hook ((go-ts-mode     . my/lsp-attach-async)
         (nix-ts-mode    . my/lsp-attach-async)
         (c-ts-mode      . my/lsp-attach-async)
         (c++-ts-mode    . my/lsp-attach-async))
  :commands (lsp lsp-deferred)
  ;; :demand runs after :init, so the vars below are set before load.
  :demand t
  :init
  ;; Do not set `read-process-output-max' here: this runs after
  ;; early-init.el and would override it.

  ;; Only the clients for the :hook modes plus python: the default
  ;; list freezes the first `(lsp)'.  A new language needs its client.
  (setq lsp-client-packages
        '(lsp-go lsp-nix lsp-clangd lsp-pyright lsp-ruff))

  (setq lsp-keymap-prefix nil
        lsp-headerline-breadcrumb-enable      nil
        lsp-modeline-code-actions-enable      nil
        lsp-modeline-diagnostics-enable       nil
        lsp-modeline-workspace-status-enable  nil
        lsp-lens-enable                       nil
        lsp-signature-auto-activate           nil
        lsp-enable-symbol-highlighting        nil
        lsp-semantic-tokens-enable            nil
        lsp-enable-indentation                nil
        lsp-enable-on-type-formatting         nil
        lsp-enable-snippet                    nil
        lsp-enable-file-watchers              nil
        lsp-log-io                            nil
        lsp-completion-show-detail            nil
        lsp-enable-text-document-color        nil
        lsp-enable-folding                    nil
        lsp-enable-dap-auto-configure         nil
        lsp-enable-links                      nil
        lsp-completion-provider               :capf
        lsp-diagnostics-provider              :flymake
        lsp-eldoc-enable-hover                nil
        lsp-eldoc-render-all                  nil
        lsp-auto-guess-root                   t
        lsp-idle-delay                        0.5)
  :config
  ;; emacs-lsp-booster: wraps the server command; the json advice
  ;; evaluates the bytecode it emits.
  (defun my/lsp-booster--final-command (orig cmd &optional test)
    (let ((result (funcall orig cmd test)))
      (if (and (executable-find "emacs-lsp-booster")
               (not test)
               (not (file-remote-p default-directory)))
          ;; hashtable, not the booster's plist default (see above).
          (append (list "emacs-lsp-booster"
                        "--json-object-type" "hashtable"
                        "--")
                  result)
        result)))
  (defun my/lsp-booster--json-parse (orig &rest args)
    (or (and (equal (following-char) ?#)
             (let ((bytecode (read (current-buffer))))
               (when (byte-code-function-p bytecode)
                 (funcall bytecode))))
        (apply orig args)))
  (advice-add 'lsp-resolve-final-command :around #'my/lsp-booster--final-command)
  (advice-add 'json-parse-buffer         :around #'my/lsp-booster--json-parse)

  ;; Off: nil fails evaluating nixpkgs as a flake input.
  (setq lsp-nix-nil-auto-eval-inputs nil)
  ;; No lsp-mode variable for `autoArchive'.  Unset, nil asks on
  ;; every start with a prompt lsp-mode cannot render.
  (lsp-register-custom-settings '(("nil.nix.flake.autoArchive" nil t))))

;; --- lsp-ui ---
(use-package lsp-ui
  :after lsp-mode
  :demand t
  :hook (lsp-mode . lsp-ui-mode)
  :init
  (setq
   lsp-ui-doc-enable             t
   lsp-ui-doc-show-with-cursor   nil
   lsp-ui-doc-show-with-mouse    nil
   lsp-ui-doc-position           'at-point
   lsp-ui-doc-max-width          80
   lsp-ui-doc-max-height         20
   lsp-ui-doc-delay              0.2
   lsp-ui-doc-border             "#525868"
   lsp-ui-sideline-enable                t
   lsp-ui-sideline-show-diagnostics      t
   lsp-ui-sideline-show-code-actions     nil
   lsp-ui-sideline-show-hover            nil
   lsp-ui-sideline-show-symbol           nil
   lsp-ui-sideline-update-mode           'line
   lsp-ui-sideline-delay                 0.2
   lsp-ui-peek-enable                    t
   lsp-ui-peek-always-show               t
   lsp-ui-peek-show-directory            t
   lsp-ui-peek-list-width                60
   lsp-ui-peek-fontify                   'always))

;; macOS Cmd-Tab orphans the doc child frame: hide it on focus loss.
(with-eval-after-load 'lsp-ui-doc
  (defun my/lsp-ui-doc--hide-on-focus-out ()
    (unless (frame-focus-state)
      (when (fboundp 'lsp-ui-doc-hide)
        (lsp-ui-doc-hide))))
  (add-function :after after-focus-change-function
                #'my/lsp-ui-doc--hide-on-focus-out))

;; lsp-mode ships no pyright client; ruff alone gives no navigation.
(use-package lsp-pyright
  :init
  (setq lsp-pyright-langserver-command "pyright")
  :hook (python-ts-mode . (lambda ()
                            (my/lsp-attach-async 'lsp-pyright))))

;; Up front, so `g e' etc. are commands in non-LSP buffers too.
(require 'flymake)

;; Explicit: buffers attached before the lazy load get no diagnostics.
(with-eval-after-load 'lsp-mode
  (require 'lsp-diagnostics))

(defun my/find-file-at-point-dwim ()
  "Open the file at point directly (vim `gf'); prompt only as fallback."
  (interactive)
  (require 'ffap)
  (let ((f (ffap-file-at-point)))
    (if (and f (file-exists-p f) (not (file-directory-p f)))
        (find-file f)
      (call-interactively #'find-file-at-point))))

;; --- LSP keys (same as nvim and Zed) ---
;; `prog-mode-map' only: `g i' stays `evil-insert-resume' in text modes.
(with-eval-after-load 'evil
  (evil-define-key 'normal prog-mode-map
    (kbd "g d") #'lsp-find-definition
    (kbd "g D") #'lsp-find-declaration
    (kbd "g r") #'lsp-find-references
    (kbd "g i") #'lsp-find-implementation
    (kbd "g t") #'lsp-find-type-definition
    (kbd "g h") #'lsp-ui-doc-glance
    (kbd "g H") #'lsp-describe-thing-at-point
    (kbd "g s") #'lsp-signature-activate
    (kbd "g R") #'lsp-rename
    (kbd "g a") #'lsp-execute-code-action
    (kbd "g w") #'xref-find-apropos
    (kbd "g f") #'my/find-file-at-point-dwim
    (kbd "g F") #'my/format-buffer
    (kbd "g e") #'flymake-goto-next-error
    (kbd "g E") #'flymake-goto-prev-error
    (kbd "g q") #'flymake-show-buffer-diagnostics
    (kbd "g Q") #'flymake-show-project-diagnostics
    (kbd "g p d") #'lsp-ui-peek-find-definitions
    (kbd "g p r") #'lsp-ui-peek-find-references
    (kbd "g p i") #'lsp-ui-peek-find-implementation
    (kbd "g p s") #'lsp-ui-peek-find-workspace-symbol))

;; Explicit require: nixpkgs autoloads do not expose `consult-xref'.
(with-eval-after-load 'consult
  (require 'consult-xref)
  (setq xref-show-xrefs-function       #'consult-xref
        xref-show-definitions-function #'consult-xref))

;; --- Completion (company) ---
;; Overlays, not child frames: macOS Cmd-Tab orphans those.  Not
;; global: that would also run in dired, magit, help.
(use-package company
  :hook ((prog-mode . company-mode)
         (text-mode . company-mode))
  :init
  ;; The stock list also loads backends for tools not used here
  ;; (bbdb, semantic, cmake, clang, gtags, etags, oddmuse).
  (setq company-backends '(company-capf company-files
                           (company-dabbrev-code company-keywords)
                           company-dabbrev)
        company-idle-delay 0.2
        company-minimum-prefix-length 3
        company-selection-wrap-around t
        company-tooltip-align-annotations t
        company-tooltip-limit 12
        company-show-quick-access t          ; M-1..M-9 to pick by number
        company-frontends '(company-pseudo-tooltip-frontend
                            company-echo-metadata-frontend)
        company-abort-on-unique-match nil
        company-require-match nil
        company-selection-default nil))

;; Do NOT add :box to company-tooltip: it lags scrolling badly.
(with-eval-after-load 'company
  (set-face-attribute 'company-tooltip nil
                      :background "#11161e" :foreground "#dfe7f0")
  (set-face-attribute 'company-tooltip-selection nil
                      :background "#3b6ea5" :foreground "#ffffff" :weight 'bold)
  (set-face-attribute 'company-tooltip-common nil
                      :foreground "#fbbf24" :weight 'bold)
  (set-face-attribute 'company-tooltip-common-selection nil
                      :foreground "#facc15" :weight 'bold)
  (set-face-attribute 'company-tooltip-annotation nil
                      :foreground "#a3aab8" :slant 'italic)
  (set-face-attribute 'company-tooltip-annotation-selection nil
                      :foreground "#e8eef7" :slant 'italic :weight 'bold)
  (set-face-attribute 'company-scrollbar-bg nil :background "#11161e")
  (set-face-attribute 'company-scrollbar-fg nil :background "#525868"))

;; --- envrc (direnv) ---
(use-package envrc
  :hook (after-init . envrc-global-mode)
  :config
  ;; Async: stock `envrc--export' blocks on a cold `use flake'.  The
  ;; advice returns 'none; the sentinel caches and applies the real
  ;; env, so a first visit briefly sees the global env.
  (require 'json)
  (defvar my/envrc--pending (make-hash-table :test 'equal)
    "Map of env-dir -> t for direnvs currently running async.
Coalesces duplicate concurrent calls for the same dir.")
  (defun my/envrc-async-export (_orig-fn env-dir)
    "Async wrapper around `envrc--export'.  Returns 'none immediately,
spawns direnv in background, applies real env when it finishes."
    (cond
     ((gethash env-dir my/envrc--pending) 'none)
     (t
      (puthash env-dir t my/envrc--pending)
      (let ((global-env (default-value 'process-environment))
            (output-buffer (generate-new-buffer " *envrc-async-out*"))
            (default-directory env-dir))
        (make-process
         :name (format "envrc-async %s" env-dir)
         :buffer output-buffer
         :command (list envrc-direnv-executable "export" "json")
         :noquery t
         :sentinel
         (lambda (proc _event)
           (when (memq (process-status proc) '(exit signal))
             (remhash env-dir my/envrc--pending)
             (let* ((exit-code (process-exit-status proc))
                    (output (and (buffer-live-p output-buffer)
                                 (with-current-buffer output-buffer
                                   (buffer-string)))))
               (when (buffer-live-p output-buffer)
                 (kill-buffer output-buffer))
               (when (and (numberp exit-code) (zerop exit-code))
                 (let ((env (if (or (null output)
                                    (string-empty-p (string-trim output)))
                                'none
                              (condition-case nil
                                  (with-temp-buffer
                                    (insert output)
                                    (goto-char (point-min))
                                    (let ((json-key-type 'string))
                                      (json-read-object)))
                                (error 'error)))))
                   (puthash (envrc--cache-key env-dir global-env)
                            env envrc--cache)
                   (dolist (buf (buffer-list))
                     (when (and (buffer-live-p buf)
                                (buffer-local-value 'envrc-mode buf))
                       (with-current-buffer buf
                         (when (equal (envrc--find-env-dir) env-dir)
                           (envrc--apply buf env)))))
                   (message "envrc: %s loaded" env-dir)))))))
        'none))))
  (advice-add 'envrc--export :around #'my/envrc-async-export))

;; --- Formatting (apheleia) ---
;; Never hooked to save.  Per-project format on save, .dir-locals.el:
;;   ((nil . ((eval . (apheleia-mode 1)))))
(use-package apheleia
  :defer t
  :commands (apheleia-format-buffer apheleia-mode)
  :config
  (setf (alist-get 'python-mode apheleia-mode-alist) 'ruff
        (alist-get 'python-ts-mode apheleia-mode-alist) 'ruff))

(defun my/format-buffer ()
  "Format the current file once, on demand.
Uses the CLI formatter apheleia knows for this mode (ruff, nixfmt,
shfmt, gofmt, ...) — works without a language server — and falls
back to the language server's formatter when there is none."
  (interactive)
  (require 'apheleia)
  (let ((formatters (apheleia--get-formatters)))
    (cond
     (formatters (apheleia-format-buffer formatters))
     ((bound-and-true-p lsp-mode) (lsp-format-buffer))
     (t (user-error "No formatter known for %s" major-mode)))))

;; On a visual selection `g F' formats those lines (needs a server).
(with-eval-after-load 'evil
  (evil-define-key 'visual prog-mode-map
    (kbd "g F") #'lsp-format-region))

;; --- Compile ---
(setq-default compile-command "")

(setq compilation-scroll-output 'first-error
      compilation-ask-about-save nil
      compilation-always-kill t
      compilation-environment '("TERM=dumb"))

(add-hook 'compilation-filter-hook #'ansi-color-compilation-filter)

(with-eval-after-load 'general
  (when (fboundp 'my/leader)
    (my/leader
      "c"  '(:ignore t :which-key "compile/run")
      "cc" '(project-compile     :which-key "compile (project)")
      "cC" '(compile             :which-key "compile (prompt)")
      "cr" '(recompile           :which-key "recompile last")
      "ck" '(kill-compilation    :which-key "kill compile")
      "cn" '(next-error          :which-key "next error")
      "cp" '(previous-error      :which-key "prev error")
      "cv" '(my/ghostel-run-command :which-key "run in ghostel")
      "c&" '(async-shell-command :which-key "background shell"))))

(provide 'config-ide)
;;; config-ide.el ends here
