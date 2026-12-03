;;; session-lite-test.el --- Tests for session save/restore -*- lexical-binding: t; -*-
;; Run: emacs --batch -l tests/emacs/session-lite-test.el -f ert-run-tests-batch-and-exit

(require 'ert)
(require 'cl-lib)

(add-to-list 'load-path
             (expand-file-name "../../modules/home/editors/emacs/lisp"
                               (file-name-directory (or load-file-name buffer-file-name))))
(require 'config-session-lite)

(defmacro my/session-test (&rest body)
  "Run BODY with temp files A, B, C and an isolated snapshot location.
Batch emacs has no GUI frame and never goes idle, so `display-graphic-p'
is stubbed and queued restore timers are run by `my/session-test-drain'."
  `(let* ((dir (file-name-as-directory (make-temp-file "session-test" t)))
          (a (expand-file-name "a.txt" dir))
          (b (expand-file-name "b.txt" dir))
          (c (expand-file-name "c.txt" dir))
          (my/session-lite-file (expand-file-name "session-lite.el" dir))
          (my/session-lite-checkpoint-dir (expand-file-name "ckpt/" dir))
          (my/session-lite--last-written nil)
          (my/session-lite--restore-pending nil)
          (timer-idle-list nil)
          (timer-list nil))
     (dolist (f (list a b c)) (with-temp-file f (insert f)))
     (cl-letf (((symbol-function 'display-graphic-p) (lambda (&rest _) t)))
       (unwind-protect (progn ,@body)
         (delete-other-windows)
         (my/session-test-kill a b c)
         (delete-directory dir t)))))

(defun my/session-test-write (snapshot)
  (with-temp-file my/session-lite-file (prin1 snapshot (current-buffer))))

(defun my/session-test-drain ()
  "Run every queued idle timer, in scheduling order."
  (dolist (timer (reverse timer-idle-list))
    (apply (timer--function timer) (timer--args timer)))
  (setq timer-idle-list nil))

(defun my/session-test-buffers-for (file)
  "Buffers standing for FILE: real ones and placeholders."
  (seq-filter (lambda (buf)
                (equal (or (buffer-file-name buf)
                           (buffer-local-value 'my/session-lite--lazy-file buf))
                       file))
              (buffer-list)))

(defun my/session-test-session-files ()
  "Files the live session currently holds (real buffers + placeholders)."
  (sort (my/session-lite--global-files) #'string<))

(defun my/session-test-kill (&rest files)
  (dolist (file files)
    (dolist (buf (my/session-test-buffers-for file))
      (let ((kill-buffer-query-functions nil)) (kill-buffer buf)))))

;;; --- save / restore round trip ---------------------------------------

(ert-deftest my/session-roundtrip-restores-every-file-and-selection ()
  "Open three files, save, lose them, restore: all three and the
selected one come back."
  (my/session-test
   (find-file-noselect a) (find-file-noselect b)
   (switch-to-buffer (find-file-noselect c))
   (my/session-lite-save)
   (my/session-test-kill a b c)
   (my/session-lite-restore)
   (should (equal (buffer-file-name (window-buffer)) c))   ; visible = real
   (my/session-test-drain)
   (should (equal (my/session-test-session-files) (list a b c)))))

(ert-deftest my/session-roundtrip-restores-split-layout ()
  "A two-window split of files comes back as the same split, same
selected window."
  (my/session-test
   (delete-other-windows)
   (switch-to-buffer (find-file-noselect a))
   (select-window (split-window-right))
   (switch-to-buffer (find-file-noselect b))
   (my/session-lite-save)
   (delete-other-windows)
   (my/session-test-kill a b)
   (my/session-lite-restore)
   (should (equal (sort (mapcar (lambda (w) (buffer-file-name (window-buffer w)))
                                (window-list nil 'no-minibuf))
                        #'string<)
                  (list a b)))
   (should (equal (buffer-file-name (window-buffer (selected-window))) b))))

(ert-deftest my/session-background-files-are-placeholders-not-opened ()
  "Non-visible files must not be read or get a major mode at restore."
  (my/session-test
   (my/session-test-write (list :version 1 :saved-at 0.0 :selected-file a
                                :global-files (list a b) :window-layout nil))
   (my/session-lite-restore)
   (my/session-test-drain)
   (let ((ph (car (my/session-test-buffers-for b))))
     (should ph)
     (should-not (buffer-file-name ph))
     (should (= 0 (buffer-size ph)))
     ;; grouped with its directory so project buffer lists include it
     (should (equal (buffer-local-value 'default-directory ph)
                    (file-name-directory b))))))

(ert-deftest my/session-opening-a-placeholder-file-leaves-one-buffer ()
  "find-file on a placeholder'd file replaces it — no empty twin."
  (my/session-test
   (my/session-test-write (list :version 1 :saved-at 0.0 :selected-file a
                                :global-files (list a b) :window-layout nil))
   (my/session-lite-restore)
   (my/session-test-drain)
   (let ((real (find-file-noselect b)))
     (should (equal (buffer-file-name real) b))
     (should (= 1 (length (my/session-test-buffers-for b)))))))

(ert-deftest my/session-visible-file-gets-no-placeholder-twin ()
  "A file opened real by the layout must not ALSO get a placeholder."
  (my/session-test
   (my/session-test-write (list :version 1 :saved-at 0.0 :selected-file a
                                :global-files (list a b) :window-layout nil))
   (my/session-lite-restore)
   ;; simulate the lazy pass being asked for the already-open file
   (my/session-lite--find-file a nil)
   (should (= 1 (length (my/session-test-buffers-for a))))))

(ert-deftest my/session-displayed-placeholder-stays-the-same-buffer ()
  "Showing a placeholder (e.g. a buffer picker previewing it) must fill
it in place.  Killing it left the picker holding a dead buffer:
\"Selecting deleted buffer\"."
  (my/session-test
   (my/session-test-write (list :version 1 :saved-at 0.0 :selected-file a
                                :global-files (list a b) :window-layout nil))
   (my/session-lite-restore)
   (my/session-test-drain)
   (let ((ph (car (my/session-test-buffers-for b))))
     (set-window-buffer (selected-window) ph)          ; the preview
     (with-current-buffer ph (my/session-lite--lazy-materialize))
     (should (buffer-live-p ph))
     (should (equal (buffer-file-name ph) b))
     (should (equal (with-current-buffer ph (buffer-string)) b))
     (should-not (buffer-modified-p ph))
     (switch-to-buffer ph)                             ; then RET on it
     (should (eq (find-file-noselect b) ph))
     (should (= 1 (length (my/session-test-buffers-for b)))))))

;;; --- files a terminal command asked emacs to edit -----------------------

(ert-deftest my/session-editor-request-buffer-is-not-saved ()
  "A buffer opened for emacsclient (commit message, decrypted vault) is
a temp file: it must not enter the session."
  (my/session-test
   (find-file-noselect a)
   (with-current-buffer (find-file-noselect b)
     (setq-local server-buffer-clients '(fake-client)))
   (should (equal (my/session-test-session-files) (list a)))))

;;; --- snapshots from the old workspace-aware version --------------------

(ert-deftest my/session-restores-old-workspace-format-snapshot ()
  "The last snapshot written before workspaces were removed must restore
in full: every file from every former workspace."
  (my/session-test
   (my/session-test-write
    (list :version 1 :saved-at 0.0 :current-workspace "config"
          :selected-file a :global-files (list a b c) :window-layout nil
          :workspaces (list (list :name "config" :selected-file a :files (list a))
                            (list :name "gonwatch" :selected-file b :files (list b c)))))
   (my/session-lite-restore)
   (my/session-test-drain)
   (should (equal (buffer-file-name (window-buffer)) a))
   (should (equal (my/session-test-session-files) (list a b c)))))

;;; --- the save-during-restore race ---------------------------------------

(ert-deftest my/session-save-during-restore-keeps-full-snapshot ()
  "A save while buffers are still being recreated must not drop files."
  (my/session-test
   (my/session-test-write (list :version 1 :saved-at 0.0 :selected-file a
                                :global-files (list a b c) :window-layout nil))
   (my/session-lite-restore)
   (should my/session-lite--restore-pending)   ; b, c still queued
   (my/session-lite-save)                      ; idle-timer / shutdown save
   (should (equal (plist-get (my/session-lite-read) :global-files) (list a b c)))))

(ert-deftest my/session-save-resumes-after-restore-finishes ()
  (my/session-test
   (my/session-test-write (list :version 1 :saved-at 0.0 :selected-file a
                                :global-files (list a b) :window-layout nil))
   (my/session-lite-restore)
   (my/session-test-drain)
   (should-not my/session-lite--restore-pending)
   (my/session-lite-save)
   (should (> (plist-get (my/session-lite-read) :saved-at) 0.0))
   (should (equal (sort (copy-sequence (plist-get (my/session-lite-read) :global-files))
                        #'string<)
                  (list a b)))))

(ert-deftest my/session-nothing-to-restore-does-not-block-saves ()
  (my/session-test
   (my/session-lite-restore)                   ; no snapshot file at all
   (should-not my/session-lite--restore-pending)))

(ert-deftest my/session-empty-snapshot-never-overwrites-a-good-one ()
  "A fresh daemon with only *scratch* must not clobber the saved session."
  (my/session-test
   (my/session-test-write (list :version 1 :saved-at 5.0 :selected-file a
                                :global-files (list a b) :window-layout nil))
   (switch-to-buffer (get-buffer-create "*scratch*"))
   (my/session-lite-save)
   (should (equal (plist-get (my/session-lite-read) :saved-at) 5.0))))

;;; session-lite-test.el ends here
