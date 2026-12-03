;;; init.el --- Personal Emacs initialization -*- lexical-binding: t; -*-
;;; Commentary:
;; Dispatcher only: configuration lives in lisp/config-*.el.
;;; Code:

(add-to-list 'load-path (expand-file-name "lisp" user-emacs-directory))

;; Append (last arg t): the first entry must stay the user eln-cache.
(add-to-list 'native-comp-eln-load-path
             (expand-file-name "lisp/eln/" user-emacs-directory) t)

;; Never JIT config files: workers compile each file alone, so
;; cross-file macros miscompile ("Invalid function: evil-define-key").
;; Plain setq: the defcustom (comp-run.el) is not loaded yet.
(setq native-comp-jit-compilation-deny-list
      '("/lisp/config-[^/]*\\.el\\'"
        "emacs-config-lisp-compiled/config-[^/]*\\.el\\'"))

;; Order matters for general / evil.
(require 'config-perf)         ; save-place, recentf, gcmh
(require 'config-ui)           ; theme, font, modeline
(require 'config-evil)         ; evil, general (SPC leader)
(require 'config-completion)   ; vertico, consult, projects
(require 'config-ide)          ; treesit, lsp, company
(require 'config-git)          ; magit, majutsu (jj), diff-hl
(require 'config-notes)        ; markdown, notdeft, scratch
(require 'config-session-lite) ; file + layout snapshots
(require 'config-files)        ; dired popup ("-")
(require 'config-term)         ; ghostel
(require 'config-llm)          ; agent-shell

(setq custom-file (expand-file-name "custom.el" user-emacs-directory))
(when (file-exists-p custom-file) (load custom-file))

(provide 'init)
;;; init.el ends here
