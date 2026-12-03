;;; early-init.el --- Early initialization -*- lexical-binding: t; no-byte-compile: t -*-
;;; Commentary:
;; Runs before package.el / GUI / theme; keep it minimal.
;;; Code:

(menu-bar-mode -1)
(tool-bar-mode -1)
(scroll-bar-mode -1)
(setq inhibit-startup-screen t
      initial-scratch-message nil
      frame-inhibit-implied-resize t)

(setq package-enable-at-startup nil
      package-quickstart nil)

;; Set to t only while hunting a slow package (`use-package-report').
(setq use-package-compute-statistics nil)

;; `setq', not `setq-default': a default leaks into buffers created
;; before the `window-setup-hook' reset and they render blank.
(setq inhibit-redisplay t
      inhibit-message t)
(add-hook 'window-setup-hook
          (lambda ()
            (setq inhibit-redisplay nil
                  inhibit-message nil)
            (redisplay)))

(setq read-process-output-max (* 4 1024 1024))

;; Drop load-path entries holding no lisp (nix adds every package
;; subdirectory: tree-sitter queries, icons, terminfo).  Each `require'
;; otherwise re-lists all ~250 of them; that was 44% of startup.
(setq load-path
      (seq-filter
       (lambda (dir)
         (and (file-directory-p dir)
              (directory-files
               dir nil "\\.\\(elc?\\|so\\|dylib\\)\\(\\.gz\\)?\\'" t 1)))
       load-path))

(when (and (boundp 'load-path-filter-function)
           (fboundp 'load-path-filter-cache-directory-files))
  (setq load-path-filter-function #'load-path-filter-cache-directory-files))

(defvar my/file-name-handler-alist-backup file-name-handler-alist)
(setq file-name-handler-alist nil
      gc-cons-threshold most-positive-fixnum
      gc-cons-percentage 0.6)

(add-hook 'after-init-hook
          (lambda ()
            (setq file-name-handler-alist my/file-name-handler-alist-backup
                  gc-cons-threshold (* 64 1024 1024)
                  gc-cons-percentage 0.1)))

(when (boundp 'native-comp-async-report-warnings-errors)
  (setq native-comp-async-report-warnings-errors 'silent))

;; Runtime JIT only: nix AOT-compiles most packages.
(setq native-comp-speed 3
      native-comp-compiler-options
      '("-O2" "-g0" "-fno-omit-frame-pointer" "-fno-finite-math-only"))

;; APPEND to `native-comp-driver-options', never replace: nixpkgs puts
;; -B/nix/store toolchain paths there and libgccjit needs them.
(with-eval-after-load 'comp
  (when (and (eq system-type 'darwin)
             (string-match-p "^aarch64-" system-configuration)
             (not (member "-mcpu=apple-m1" native-comp-driver-options)))
    (setq native-comp-driver-options
          (append native-comp-driver-options '("-mcpu=apple-m1")))))

(setq bidi-inhibit-bpa t
      inhibit-compacting-font-caches t
      frame-resize-pixelwise t)
;; No bidi reordering: fine for English and code only.
(setq-default bidi-display-reordering 'left-to-right
              bidi-paragraph-direction 'left-to-right)

(setq inhibit-x-resources t)

;; Cost: file extensions match case-sensitively.
(setq auto-mode-case-fold nil)

(add-to-list 'default-frame-alist '(undecorated . t))

;; Maximized so layout is never computed against a small frame.
(add-to-list 'default-frame-alist '(fullscreen . maximized))
(add-to-list 'default-frame-alist '(width  . 140))
(add-to-list 'default-frame-alist '(height . 45))

(provide 'early-init)
;;; early-init.el ends here
