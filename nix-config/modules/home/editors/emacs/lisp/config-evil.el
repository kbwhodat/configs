;;; config-evil.el --- Evil + leader + which-key -*- lexical-binding: t; -*-
;;; Commentary:
;; evil-collection init is deferred to 0.5s idle.
;;; Code:

;; Must be set before evil loads.
(setq evil-want-C-u-scroll t
      evil-want-C-i-jump t
      evil-want-keybinding nil)

(use-package evil
  :init
  (setq evil-undo-system 'undo-fu
        evil-normal-state-cursor '(box . 1)
        evil-insert-state-cursor '(bar . 1)
        evil-visual-state-cursor '(hollow . 1))
  :config
  (evil-mode 1))

(use-package evil-collection
  :after evil
  :config
  (run-with-idle-timer
   0.5 nil
   (lambda () (evil-collection-init))))

;; Buffers restored before evil-collection-init stick in emacs state.
(defun my/evil-normalize-existing-buffers (&rest _)
  "Fix buffers evil-initialized before their mode was registered."
  (dolist (buf (buffer-list))
    (with-current-buffer buf
      (when (and (bound-and-true-p evil-local-mode)
                 (eq evil-state 'emacs)
                 (not (eq (evil-initial-state-for-buffer) 'emacs)))
        (ignore-errors (evil-change-to-initial-state))))))
(with-eval-after-load 'evil-collection
  (add-hook 'evil-collection-setup-hook #'my/evil-normalize-existing-buffers))

(use-package evil-surround
  :after evil
  :config (global-evil-surround-mode 1))

;; `gcc' toggles a line; `gc' is an operator (`gcap', visual + `gc').
(use-package evil-commentary
  :after evil
  :config (evil-commentary-mode 1))

;; C-6, not C-^: GUI emacs reports C-6 (terminals send C-^).
(with-eval-after-load 'evil
  (define-key evil-normal-state-map (kbd "C-6") #'evil-switch-to-windows-last-buffer)
  (define-key evil-motion-state-map (kbd "C-6") #'evil-switch-to-windows-last-buffer))

;; C-q = C-v (block visual); insert state keeps `quoted-insert'.
(with-eval-after-load 'evil
  (define-key evil-normal-state-map (kbd "C-q") #'evil-visual-block)
  (define-key evil-motion-state-map (kbd "C-q") #'evil-visual-block)
  (define-key evil-visual-state-map (kbd "C-q") #'evil-visual-block))

(use-package undo-fu :after evil)
(use-package undo-fu-session
  :after undo-fu
  :config (global-undo-fu-session-mode 1))

;; which-key is not loaded (labels are inert): prefix + C-h lists keys
;; via embark (config-completion.el).

(use-package general
  :config
  ;; M-SPC below needs the keymap value; the symbol fails `commandp'.
  (defvar my/leader-prefix-map (make-sparse-keymap)
    "Leader keymap.  Invoked by both `SPC' and `M-SPC' in every state.")

  (general-create-definer my/leader
    ;; Not insert/emacs state: SPC must stay plain for typing.
    :states '(normal visual motion)
    :keymaps 'override
    :prefix "SPC"
    :prefix-map 'my/leader-prefix-map)

  ;; M-SPC = leader in every state; it must also be listed in
  ;; `ghostel-keymap-exceptions' (config-term.el).
  (define-key general-override-mode-map (kbd "M-SPC") my/leader-prefix-map)

  ;; Motion-state SPC beats the override map in help/magit buffers.
  (with-eval-after-load 'evil
    (define-key evil-motion-state-map (kbd "SPC") my/leader-prefix-map))

  (defun my/windmove-quiet (orig &rest args)
    "Turn windmove's edge errors into a calm no-op message."
    (condition-case nil
        (apply orig args)
      ((user-error error) (message "no window there"))))
  (dolist (fn '(windmove-left windmove-right windmove-up windmove-down))
    (advice-add fn :around #'my/windmove-quiet))
  (my/leader
    "h" '(windmove-left  :which-key "← window")
    "j" '(windmove-down  :which-key "↓ window")
    "k" '(windmove-up    :which-key "↑ window")
    "l" '(windmove-right :which-key "→ window"))

  (my/leader
    "b"  '(:ignore t :which-key "buffers")
    "bb" '(consult-buffer      :which-key "switch (all buffers)")
    ;; not `kill-this-buffer': it errors outside a menu since emacs 30
    "bd" '(kill-buffer         :which-key "kill (pick)")
    "bq" '(bury-buffer         :which-key "bury (hide, keep)")
    "d"  '(kill-current-buffer :which-key "kill current")
    "D"  '(bury-buffer         :which-key "bury current")
    "TAB" '(evil-switch-to-windows-last-buffer :which-key "last buffer")
    ";"  '(my/previous-file-buffer :which-key "prev buffer (project)")
    "'"  '(my/next-file-buffer     :which-key "next buffer (project)")
    "q"  '(save-buffers-kill-terminal :which-key "quit"))

  (defun my/split-below ()
    (interactive) (split-window-below) (other-window 1))
  (defun my/split-right ()
    (interactive) (split-window-right) (other-window 1))
  (defvar my/window-focus-configuration nil
    "Window configuration saved before focusing one window.")
  (defun my/window-focus-toggle ()
    "Toggle the selected window between focused and restored layout."
    (interactive)
    (if my/window-focus-configuration
        (let ((config my/window-focus-configuration))
          (setq my/window-focus-configuration nil)
          (set-window-configuration config))
      (when (window-parameter (selected-window) 'window-side)
        (user-error "Cannot focus a side window"))
      (setq my/window-focus-configuration (current-window-configuration))
      (delete-other-windows)))
  (my/leader
    "-"  '(my/split-below     :which-key "split below")
    "\\" '(my/split-right     :which-key "split right")
    "w"  '(:ignore t :which-key "windows")
    "wv" '(split-window-right :which-key "vsplit")
    "ws" '(split-window-below :which-key "hsplit")
    "wf" '(my/window-focus-toggle :which-key "focus toggle")
    "wd" '(delete-window      :which-key "close")
    "wk" '(my/popup-close-all :which-key "close ALL popups")
    "wu" '(winner-undo        :which-key "layout undo")
    "wr" '(winner-redo        :which-key "layout redo"))

  ;; Help is SPC ? because SPC h is windmove.
  (my/leader
    "?"   '(:ignore t :which-key "help")
    "? k" '(helpful-key       :which-key "describe key")
    "? f" '(helpful-callable  :which-key "describe func")
    "? v" '(helpful-variable  :which-key "describe var")
    "? m" '(describe-mode     :which-key "describe mode"))

  (my/leader
    "t"  '(:ignore t :which-key "toggle")
    "tl" '(display-line-numbers-mode :which-key "line numbers")
    "tw" '(visual-line-mode          :which-key "wrap")))

(use-package helpful
  :defer t
  :commands (helpful-callable helpful-variable helpful-key helpful-command
             helpful-at-point)
  :bind (("C-h f" . helpful-callable)
         ("C-h v" . helpful-variable)
         ("C-h k" . helpful-key)
         ("C-h x" . helpful-command)
         ("C-h o" . helpful-symbol)))

;; Tree-sitter text objects: if/af function, ic/ac class, ia/aa
;; argument, il/al loop.
(use-package evil-textobj-tree-sitter
  :after evil
  :config
  (define-key evil-outer-text-objects-map "f"
              (evil-textobj-tree-sitter-get-textobj "function.outer"))
  (define-key evil-inner-text-objects-map "f"
              (evil-textobj-tree-sitter-get-textobj "function.inner"))
  (define-key evil-outer-text-objects-map "c"
              (evil-textobj-tree-sitter-get-textobj "class.outer"))
  (define-key evil-inner-text-objects-map "c"
              (evil-textobj-tree-sitter-get-textobj "class.inner"))
  (define-key evil-outer-text-objects-map "a"
              (evil-textobj-tree-sitter-get-textobj "parameter.outer"))
  (define-key evil-inner-text-objects-map "a"
              (evil-textobj-tree-sitter-get-textobj "parameter.inner"))
  (define-key evil-outer-text-objects-map "l"
              (evil-textobj-tree-sitter-get-textobj "loop.outer"))
  (define-key evil-inner-text-objects-map "l"
              (evil-textobj-tree-sitter-get-textobj "loop.inner")))

;; Avy is SPC SPC because SPC j is windmove.
(use-package avy
  :defer t
  :commands (avy-goto-word-1 avy-goto-line avy-goto-char-timer)
  :init
  (with-eval-after-load 'general
    (when (fboundp 'my/leader)
      (my/leader
        "SPC"   '(:ignore t :which-key "jump")
        "SPC w" '(avy-goto-word-1     :which-key "word")
        "SPC l" '(avy-goto-line       :which-key "line")
        "SPC c" '(avy-goto-char-timer :which-key "char")))))

(provide 'config-evil)
;;; config-evil.el ends here
