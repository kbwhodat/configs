;;; config-session-lite.el --- Fast file + layout session snapshots -*- lexical-binding: t; -*-
;;; Commentary:
;; This is intentionally narrower than `desktop-save-mode'.  It persists
;; ONE list of file-backed buffers (most recently used first), the
;; selected file, and the file-backed split layout of the GUI frame.
;; It avoids restoring processes, special buffers, TRAMP, and other
;; slow/brittle state.
;;
;; Restore rule: what you can SEE is opened for real, immediately;
;; everything else comes back as a lazy placeholder that turns into the
;; real buffer the first time it is displayed.  Background restore
;; never does file I/O or major-mode init.
;;
;; Snapshots written by the older workspace-aware version (extra
;; `:workspaces' / `:current-workspace' keys) still restore: they carry
;; the same `:global-files', `:selected-file' and `:window-layout'.
;;; Code:

(require 'cl-lib)
(require 'seq)

(defvar my/session-lite-file
  (expand-file-name "session-lite.el" user-emacs-directory)
  "File where the lightweight session snapshot is stored.")

(defvar my/session-lite-max-buffers 80
  "Maximum number of file buffers saved in the MRU list.")

(defvar my/session-lite-max-file-size (* 5 1024 1024)
  "Maximum file size, in bytes, eligible for lightweight restore.")

(defvar my/session-lite-save-idle-delay 1
  "Idle delay, in seconds, before saving the lightweight session.")

(defvar my/session-lite-restore-idle-delay 0.2
  "Idle delay, in seconds, between lazy restored buffers.")

(defvar my/session-lite--last-written nil
  "Comparable form of the most recently written snapshot.
The repeating idle timer calls `my/session-lite-save' after every
pause in editing; most of those snapshots are identical to what is
already on disk.  Caching the last write (minus the `:saved-at'
stamp, which always differs) lets the save skip the stat-walk
serialization + disk write when nothing actually changed.")

(defvar my/session-lite--restored nil
  "Non-nil after the first GUI-frame restore attempt.")

(defvar my/session-lite--restore-pending nil
  "Non-nil from the start of a restore until its last lazy buffer exists.
Restore recreates buffers one per idle tick, so for several seconds
the live state is only PART of the saved session.  Automatic saves are
skipped while this is set: a save (idle timer, frame close, shutdown)
in that window would overwrite the complete on-disk snapshot with the
partial one, and a daemon bounce right after would make the loss
permanent — the files restored last would be gone.")

(defun my/session-lite--restore-done ()
  "Mark the lazy restore finished so automatic saves resume."
  (setq my/session-lite--restore-pending nil))

(defun my/session-lite--file-eligible-p (file)
  "Return non-nil when FILE is cheap and useful to restore."
  (and file
       (stringp file)
       (not (file-remote-p file))
       (file-exists-p file)
       (file-readable-p file)
       (let ((attrs (file-attributes file)))
         (and attrs
              (numberp (file-attribute-size attrs))
              (<= (file-attribute-size attrs)
                  my/session-lite-max-file-size)))))

(defvar my/session-lite--open-real nil
  "Bind non-nil to force `my/session-lite--find-file' to open REAL buffers.
The window-layout restore displays its buffers immediately — lazy
placeholders there fire the materialize hook in the middle of
`window-state-put', which kills buffers out from under it and
collapses the layout.  Visible buffers are opened real; laziness is
for buffers nobody is looking at.")

(defvar-local my/session-lite--lazy-file nil
  "File this buffer is a lazy placeholder for.
Opening a file for real runs its major mode, which can be slow or
even block (a heavy mode once froze the UI for 10+ s inside the
background restore timers).  Placeholders appear in the buffer list
instantly; the real file loads on first display via
`my/session-lite--lazy-materialize'.")

(defun my/session-lite--buffer-file (buffer)
  "Return BUFFER's truename-free file name when it should be restored.
Placeholders count as their target file so unopened lazy documents
stay in every future snapshot."
  (when (buffer-live-p buffer)
    (with-current-buffer buffer
      (let ((file (or buffer-file-name my/session-lite--lazy-file)))
        ;; a file a terminal command asked emacs to edit (commit
        ;; message, decrypted vault) is a temp file, never restored
        (when (and (my/session-lite--file-eligible-p file)
                   (not (bound-and-true-p server-buffer-clients)))
          file)))))

(defun my/session-lite--buffers-to-files (buffers)
  "Return restoreable file names for BUFFERS, preserving order."
  (cl-loop with seen = nil
           for buffer in buffers
           for file = (my/session-lite--buffer-file buffer)
           when (and file (not (member file seen)))
           collect file into files
           and do (push file seen)
           finally return files))

(defun my/session-lite--global-files ()
  "Return the current file-backed buffer list in MRU order."
  (seq-take (my/session-lite--buffers-to-files (buffer-list))
            my/session-lite-max-buffers))

(defun my/session-lite--selected-file ()
  "Return the file to restore as selected.
The current buffer's file, else the most recently used file."
  (or (my/session-lite--buffer-file (current-buffer))
      (car (my/session-lite--global-files))))

(defun my/session-lite--proper-list-p (value)
  "Return non-nil when VALUE is a proper list."
  (let ((tail value))
    (while (consp tail)
      (setq tail (cdr tail)))
    (null tail)))

(defun my/session-lite--window-state-buffer-names (state)
  "Return buffer names referenced by writable window STATE."
  (cond
   ((and (consp state)
         (eq (car state) 'buffer)
         (stringp (cadr state)))
    (list (cadr state)))
   ((and (consp state)
         (my/session-lite--proper-list-p state))
    (cl-loop for item in state
             append (my/session-lite--window-state-buffer-names item)))))

(defun my/session-lite--window-layout-buffer-snapshot (name)
  "Return a serializable snapshot for buffer NAME, or nil.
File buffers record their path.  Global `*scratch*' is recorded by
name so a scratch left visible in a split — e.g. code | notes — comes
back in that split (persistent-scratch owns its content)."
  (let ((buffer (get-buffer name)))
    (when buffer
      (let ((file (my/session-lite--buffer-file buffer)))
        (cond
         (file (list :name name :file file))
         ((equal name "*scratch*") (list :name name :global-scratch t)))))))

(defun my/session-lite--window-layout-snapshot (&optional frame)
  "Return FRAME's file-backed split layout, or nil.
Side windows are intentionally excluded by snapshotting the frame's main
window only.  If any main-window leaf is neither file-backed nor the
global scratch, no layout is saved; restore then falls back to the
selected file."
  (let* ((target (or frame (selected-frame)))
         (state (window-state-get (window-main-window target) t))
         (names (my/session-lite--window-state-buffer-names state))
         (buffers (delq nil
                        (mapcar #'my/session-lite--window-layout-buffer-snapshot
                                names))))
    (when (and (> (length names) 1)
               (= (length names) (length buffers)))
      (list :buffers buffers
            :state state
            ;; `window-state-put' does NOT restore window selection —
            ;; record which leaf was selected so restore can reselect it.
            :selected (buffer-name
                       (window-buffer (frame-selected-window target)))))))

(defun my/session-lite-build-snapshot (&optional frame)
  "Build the lightweight session snapshot from FRAME."
  (let ((target (or frame (selected-frame))))
    (with-selected-frame target
      (list :version 1
            :saved-at (float-time)
            :selected-file (my/session-lite--selected-file)
            :global-files (my/session-lite--global-files)
            :window-layout (my/session-lite--window-layout-snapshot target)))))

(defun my/session-lite--snapshot-empty-p (snapshot)
  "Return non-nil when SNAPSHOT has no useful restore target."
  (and (null (plist-get snapshot :selected-file))
       (null (plist-get snapshot :global-files))))

(defun my/session-lite--comparable (snapshot)
  "Return SNAPSHOT with the `:saved-at' stamp neutralized for `equal'."
  (let ((copy (copy-sequence snapshot)))
    (plist-put copy :saved-at nil)))

(defun my/session-lite-save (&optional force frame)
  "Persist the current lightweight session snapshot.
Automatic saves skip: while a restore is still in progress (the live
state is partial), empty snapshots (so a fresh daemon does not replace
the last useful session with only `*scratch*'), and unchanged
snapshots (so the repeating idle timer doesn't rewrite an identical
file after every editing pause).  FORCE writes regardless."
  (interactive "P")
  ;; Idle-timer saves run with whatever frame is selected — often the
  ;; daemon's invisible TTY frame, whose "layout" is a single window.
  ;; Default to a live GUI frame so periodic snapshots capture what the
  ;; user actually sees.  With NO GUI frame left (window closed; daemon
  ;; lingers) there is nothing trustworthy to snapshot: skip, unless
  ;; forced.
  (let ((frame (or (and (frame-live-p frame) frame)
                   (seq-find (lambda (f)
                               (and (frame-live-p f) (display-graphic-p f)))
                             (frame-list))
                   (and force (selected-frame)))))
    (when frame
      (let ((snapshot (my/session-lite-build-snapshot frame))
            (dir (file-name-directory my/session-lite-file)))
        (unless (and (not force)
                     (or my/session-lite--restore-pending
                         (my/session-lite--snapshot-empty-p snapshot)
                         (equal (my/session-lite--comparable snapshot)
                                my/session-lite--last-written)))
          (unless (file-directory-p dir)
            (make-directory dir t))
          (with-temp-file my/session-lite-file
            (let ((print-length nil)
                  (print-level nil))
              (prin1 snapshot (current-buffer))))
          (setq my/session-lite--last-written
                (my/session-lite--comparable snapshot))
          (my/session-lite--checkpoint snapshot))))))

;; --- Known-good checkpoints (recover from silent degradation) --------
(defvar my/session-lite-checkpoint-dir
  (expand-file-name "session-lite.d/" user-emacs-directory)
  "Directory holding timestamped known-good session checkpoints.")

(defvar my/session-lite-checkpoint-interval 3600
  "Minimum seconds between checkpoints.")

(defvar my/session-lite-checkpoint-keep 24
  "Number of newest checkpoints to retain.")

(defvar my/session-lite--last-checkpoint 0
  "`float-time' of the last checkpoint write (0 = none this session).")

(defun my/session-lite--checkpoint (snapshot)
  "Write SNAPSHOT to a timestamped checkpoint, throttled + non-empty only."
  (when (and (plist-get snapshot :global-files)
             (> (- (float-time) my/session-lite--last-checkpoint)
                my/session-lite-checkpoint-interval))
    (setq my/session-lite--last-checkpoint (float-time))
    (make-directory my/session-lite-checkpoint-dir t)
    (with-temp-file (expand-file-name
                     (format-time-string "session-%Y%m%d-%H%M%S.el")
                     my/session-lite-checkpoint-dir)
      (let ((print-length nil) (print-level nil))
        (prin1 snapshot (current-buffer))))
    ;; prune to the newest N (filenames sort chronologically)
    (let ((files (sort (directory-files my/session-lite-checkpoint-dir t
                                        "\\`session-.*\\.el\\'")
                       #'string<)))
      (dolist (old (butlast files my/session-lite-checkpoint-keep))
        (ignore-errors (delete-file old))))))

(defun my/session-lite--checkpoint-summary (file)
  "Return a one-line \"timestamp — N files\" summary of checkpoint FILE."
  (condition-case nil
      (let ((s (with-temp-buffer (insert-file-contents file) (read (current-buffer)))))
        (format "%s  —  %d files"
                (replace-regexp-in-string
                 "session-\\([0-9]\\{8\\}\\)-\\([0-9]\\{6\\}\\)\\.el"
                 "\\1.\\2" (file-name-nondirectory file))
                (length (plist-get s :global-files))))
    (error (file-name-nondirectory file))))

(defun my/session-lite-rollback ()
  "Restore session state from a chosen known-good checkpoint.
Promotes the picked checkpoint to the live snapshot and restores it —
your escape hatch when a session degrades and the 1-second autosave
has already overwritten the good state."
  (interactive)
  (let ((files (nreverse (sort (directory-files
                                my/session-lite-checkpoint-dir t
                                "\\`session-.*\\.el\\'")
                               #'string<))))
    (unless files (user-error "No session checkpoints yet"))
    (let* ((alist (mapcar (lambda (f)
                            (cons (my/session-lite--checkpoint-summary f) f))
                          files))
           (pick (completing-read "Roll back to checkpoint: " alist nil t))
           (file (cdr (assoc pick alist))))
      (when file
        (copy-file file my/session-lite-file t)
        (setq my/session-lite--last-written nil)   ; force next save
        (setq my/session-lite--restored nil)       ; allow re-restore
        (my/session-lite-restore)
        (message "session-lite: rolled back to %s" (file-name-nondirectory file))))))

(defun my/session-lite-read ()
  "Read the lightweight session snapshot from disk."
  (when (file-readable-p my/session-lite-file)
    (with-temp-buffer
      (insert-file-contents my/session-lite-file)
      (read (current-buffer)))))

(defun my/session-lite--find-file (file &optional select)
  "Open FILE cheaply.  SELECT means show it in the selected window.
Background opens (no SELECT, no `my/session-lite--open-real') only
create a lazy placeholder: real opens run major-mode init inside the
restore timers — org-mode's cold load stuttered the first frame
paint, heavier modes blocked for seconds.  Rule: background restore never does
file I/O or mode init; the real buffer materializes on first display."
  (when (my/session-lite--file-eligible-p file)
    (if (and (not select) (not my/session-lite--open-real))
        (my/session-lite--lazy-placeholder file)
      (let* ((enable-local-variables nil)
             (buffer (find-file-noselect file)))
        (when select
          (switch-to-buffer buffer))
        buffer))))

(defun my/session-lite--lazy-placeholder (file)
  "Return a buffer standing in for FILE without opening it.
A buffer already visiting FILE (e.g. opened real by the layout
restore) is returned as-is, so a file never gets a second, empty
twin in the buffer list."
  (or (get-file-buffer file)
      (let* ((name (file-name-nondirectory file))
             (existing (get-buffer name))
             (buf (if (and existing
                           (equal (buffer-local-value 'my/session-lite--lazy-file
                                                      existing)
                                  file))
                      existing
                    (generate-new-buffer name))))
        (with-current-buffer buf
          (setq my/session-lite--lazy-file file
                ;; project-scoped buffer lists group by directory
                default-directory (file-name-directory file)
                buffer-read-only t)
          (add-hook 'window-configuration-change-hook
                    #'my/session-lite--lazy-materialize nil t))
        buf)))

;; A placeholder becomes the real buffer IN PLACE — same buffer object.
;; It used to be killed and replaced, which left anything still holding
;; it (a buffer picker's candidate list, previewing as you move) with a
;; dead buffer: "Selecting deleted buffer".
(defun my/session-lite--lazy-fill (placeholder)
  "Turn PLACEHOLDER into a normal buffer visiting its file."
  (with-current-buffer placeholder
    (when-let* ((file my/session-lite--lazy-file))
      (remove-hook 'window-configuration-change-hook
                   #'my/session-lite--lazy-materialize t)
      (setq my/session-lite--lazy-file nil   ; block re-entry
            buffer-read-only nil)
      (set-visited-file-name file t)
      (let ((missing (not (file-exists-p file)))
            (enable-local-variables nil))
        (unless missing
          (insert-file-contents file t))
        (after-find-file missing t)))))

(defun my/session-lite--lazy-resolve (orig filename &rest args)
  "Fill any lazy placeholder for FILENAME before a real open.
Without this, `find-file'/grep-jump/consult into a file that restore
placeholder'd creates a SECOND buffer next to the empty placeholder."
  (let* ((full (ignore-errors (expand-file-name filename)))
         (ph (and full
                  (seq-find (lambda (b)
                              (equal (buffer-local-value
                                      'my/session-lite--lazy-file b)
                                     full))
                            (buffer-list)))))
    (when ph
      (my/session-lite--lazy-fill ph))
    (apply orig filename args)))
(advice-add 'find-file-noselect :around #'my/session-lite--lazy-resolve)

(defun my/session-lite--lazy-materialize ()
  "Fill a lazy placeholder the first time it is displayed.
Runs from the placeholder's buffer-local
`window-configuration-change-hook'.  Any slow mode init happens HERE,
as a direct consequence of user intent, instead of inside background
restore timers."
  (when (and my/session-lite--lazy-file
             (get-buffer-window (current-buffer) t))
    (my/session-lite--lazy-fill (current-buffer))))

(defun my/session-lite--window-layout-entry-buffer (entry)
  "Return (opening/creating) the live buffer for layout ENTRY.
File entries open real (they are about to be visible); the global
`*scratch*' is recreated by name (persistent-scratch owns its content)."
  (let ((file (plist-get entry :file)))
    (cond
     (file (my/session-lite--find-file file nil))
     ((plist-get entry :global-scratch) (get-buffer-create "*scratch*")))))

(defun my/session-lite--window-layout-buffer (saved-name buffers)
  "Return the live buffer for SAVED-NAME described by BUFFERS."
  (when-let* ((entry (seq-find (lambda (buffer)
                                 (equal (plist-get buffer :name) saved-name))
                               buffers)))
    (my/session-lite--window-layout-entry-buffer entry)))

(defun my/session-lite--window-layout-open-buffers (buffers)
  "Open every buffer required by BUFFERS (files real, scratch recreated)."
  (cl-every #'my/session-lite--window-layout-entry-buffer buffers))

(defun my/session-lite--rewrite-window-layout-buffer-names (state buffers)
  "Rewrite saved buffer names in STATE to the live names for BUFFERS."
  (cond
   ((and (consp state)
         (eq (car state) 'buffer)
         (stringp (cadr state)))
    (let ((buffer (my/session-lite--window-layout-buffer (cadr state) buffers)))
      (if buffer
          (cons 'buffer (cons (buffer-name buffer) (cddr state)))
        state)))
   ((and (consp state)
         (my/session-lite--proper-list-p state))
    (mapcar (lambda (item)
              (my/session-lite--rewrite-window-layout-buffer-names item buffers))
            state))
   (t state)))

(defun my/session-lite--restore-window-layout (layout &optional frame)
  "Restore file-backed window LAYOUT.
Return non-nil on success.  Failures are soft so the caller can fall
back to simple selected-file restore."
  (let ((target (or frame (selected-frame)))
        (state (plist-get layout :state))
        (buffers (plist-get layout :buffers))
        ;; layout buffers become visible NOW — open them real, not lazy
        (my/session-lite--open-real t))
    (when (and state buffers)
      (condition-case err
          (when (my/session-lite--window-layout-open-buffers buffers)
            (with-selected-frame target
              (delete-other-windows)
              (window-state-put
               (my/session-lite--rewrite-window-layout-buffer-names state buffers)
               (frame-root-window target)
               'safe)
              ;; reselect the window the user actually quit from
              (when-let* ((sel (plist-get layout :selected))
                          (buf (my/session-lite--window-layout-buffer sel buffers))
                          (win (get-buffer-window buf target)))
                (select-window win)))
            t)
        (error
         (message "session-lite window layout restore failed: %S" err)
         nil)))))

(defun my/session-lite--restore-files-lazily (files)
  "Recreate FILES as lazy placeholders, one per idle tick, in order."
  (let ((delay my/session-lite-restore-idle-delay))
    (dolist (file files)
      (run-with-idle-timer
       delay nil
       (lambda (target) (my/session-lite--find-file target nil))
       file)
      (setq delay (+ delay my/session-lite-restore-idle-delay)))
    ;; after the last file: restore is complete, saves may resume
    (run-with-idle-timer delay nil #'my/session-lite--restore-done)))

(defun my/session-lite-restore (&optional frame)
  "Restore the lightweight session snapshot into FRAME."
  (interactive)
  (let ((target (or frame (selected-frame))))
    (with-selected-frame target
      (let* ((snapshot (my/session-lite-read))
             (valid (and (listp snapshot)
                         (equal (plist-get snapshot :version) 1)))
             (selected-file (plist-get snapshot :selected-file))
             (global-files (plist-get snapshot :global-files))
             (window-layout (plist-get snapshot :window-layout)))
        ;; Nothing restorable = nothing pending; otherwise the lazy
        ;; restore below clears the flag after its last file.
        (setq my/session-lite--restore-pending valid)
        (when valid
          ;; Visible state first, for real: the split layout, or just
          ;; the selected file when no layout was saved / it fails.
          (unless (my/session-lite--restore-window-layout window-layout target)
            (my/session-lite--find-file selected-file t))
          ;; Everything else trickles in as placeholders, MRU order.
          (my/session-lite--restore-files-lazily
           (seq-remove (lambda (file) (equal file selected-file))
                       global-files)))))))

(defun my/session-lite-restore-on-gui-frame (&optional frame)
  "Restore session once when a graphical FRAME becomes available.
FRAME is passed by `after-make-frame-functions'.  Checking the explicit
FRAME (not `(display-graphic-p)' on whatever happens to be selected
during a server-side eval) is the critical fix: the
`(make-frame ...)' inside `my/raise-or-make-frame' runs while the
selected frame is still the daemon's TTY F1, which `display-graphic-p'
would report as non-graphical.

PERF: the restore runs synchronously; on first `emacsclient -c' that
would block the new frame's first paint (a black box for seconds).
Defer it by 0.1 s so the frame paints first, then the session swaps
in.  The idempotent guard (`my/session-lite--restored') still flips
immediately so a second frame opened during that window doesn't queue
a duplicate restore."
  (let ((target (or frame (selected-frame))))
    (when (and (not my/session-lite--restored)
               (frame-live-p target)
               (display-graphic-p target))
      (setq my/session-lite--restored t
            my/session-lite--restore-pending t)
      (run-with-timer
       0.1 nil
       (lambda (f)
         (condition-case err
             (when (frame-live-p f)
               (my/session-lite-restore f))
           (error
            (setq my/session-lite--restored nil
                  my/session-lite--restore-pending nil)
            (message "session-lite restore failed: %S" err))))
       target))))

(defun my/session-lite-save-on-frame-close (frame)
  "Save the session when a frame closes, covering Cmd+Q-style exits."
  (my/session-lite-save nil frame))

(defun my/session-lite-save-before-kill ()
  "Save the session before Emacs confirms shutdown.
Return t so `kill-emacs-query-functions' continues normally."
  (my/session-lite-save)
  t)

(defun my/session-lite-mode-enable ()
  "Enable lightweight session persistence.
Save triggers (in order of importance):
  - 1-second idle timer: catches all normal editing
  - delete-frame-functions: catches Cmd+Q-style frame close
  - kill-emacs-hook / kill-emacs-query-functions: catches daemon shutdown"
  (remove-hook 'kill-emacs-hook #'my/session-lite-save)
  (remove-hook 'kill-emacs-query-functions #'my/session-lite-save-before-kill)
  (remove-hook 'delete-frame-functions #'my/session-lite-save-on-frame-close)
  (remove-hook 'after-make-frame-functions #'my/session-lite-restore-on-gui-frame)
  (add-hook 'kill-emacs-hook #'my/session-lite-save)
  (add-hook 'kill-emacs-query-functions #'my/session-lite-save-before-kill -90)
  ;; Run before `server-handle-delete-frame' tears down emacsclient frames.
  (add-hook 'delete-frame-functions #'my/session-lite-save-on-frame-close -90)
  ;; `after-make-frame-functions' fires for every frame, including the
  ;; first GUI frame an emacsclient creates.
  (add-hook 'after-make-frame-functions #'my/session-lite-restore-on-gui-frame)
  (run-with-idle-timer my/session-lite-save-idle-delay t #'my/session-lite-save))

(my/session-lite-mode-enable)

(provide 'config-session-lite)
;;; config-session-lite.el ends here
