;;; config-llm.el --- LLM tooling (agent-shell + ACP) -*- lexical-binding: t; -*-
;;; Commentary:
;; ACP bridge `claude-agent-acp': pkgs/by-name/claude-agent-acp/.
;;; Code:

;; --- region rewrite ---

(defcustom my/claude-rewrite-system-prompt
  (concat
   "You are rewriting a code/text snippet that will REPLACE the user's selection in their editor.\n"
   "\n"
   "Output rules (STRICT):\n"
   "- Output ONLY the replacement content.\n"
   "- NO markdown code fences (```), NO language tag, NO preamble, NO explanation, NO trailing commentary.\n"
   "- Preserve the EXACT leading indentation of every line you output, matching the indentation level of the snippet you were given.\n"
   "- Preserve the original style of the file (tabs vs spaces, indent width, trailing newline).\n"
   "- If the snippet had a trailing newline, your output should too; if not, no extra newline.\n"
   "- If the user's instruction is unclear, make the most reasonable interpretation.  Do NOT ask for clarification.")
  "System prompt for `my/claude-rewrite-region'.  Tightened to keep
claude from wrapping output in markdown fences or shifting
indentation — the two failure modes that made the response unusable
as a direct buffer replacement."
  :type 'string
  :group 'agent-shell)

(defcustom my/claude-rewrite-context-lines 4
  "How many lines BEFORE and AFTER the selected region to include
as surrounding context in the claude prompt.  Helps claude infer the
language, indentation level, and local conventions without exposing
the whole file.  0 disables context.  ~4 covers most use cases without
blowing up the prompt."
  :type 'integer
  :group 'agent-shell)

(defun my/claude-rewrite--strip-fences (text)
  "Remove ```lang ... ``` wrapping that LLMs add even when told not to.
Only strips if the FIRST line is a fence and the LAST line is a fence —
won't damage prose that happens to contain backticks mid-content."
  (let ((trimmed (string-trim text)))
    (if (and (string-match-p "\\````[a-zA-Z0-9_+-]*\n" trimmed)
             (string-match-p "\n```\\'" trimmed))
        (replace-regexp-in-string
         "\\````[a-zA-Z0-9_+-]*\n\\|\n```\\'" "" trimmed)
      text)))

(defun my/claude-rewrite--surrounding-context (beg end nlines)
  "Return up to NLINES lines before BEG and after END as context strings.
Returns (BEFORE . AFTER) where each side is a string ending in a
newline (or empty if no context available).  Used to give claude
enough surrounding code to infer indentation level + local conventions
without sending the whole file."
  (if (<= nlines 0)
      (cons "" "")
    (cons
     (save-excursion
       (goto-char beg)
       (let ((ctx-start (save-excursion
                          (forward-line (- nlines))
                          (point))))
         (buffer-substring-no-properties ctx-start beg)))
     (save-excursion
       (goto-char end)
       (let ((ctx-end (save-excursion
                        (forward-line (1+ nlines))
                        (point))))
         (buffer-substring-no-properties end ctx-end))))))

(defun my/claude-rewrite--language ()
  "Return a short language tag for the current buffer (e.g. \"python\",
\"elisp\", \"go\").  Falls back to major-mode name minus -mode."
  (let ((mode (symbol-name major-mode)))
    (replace-regexp-in-string "\\(-ts\\)?-mode\\'" "" mode)))

(defun my/claude-rewrite-region (instruction)
  "Replace the active region with claude's rewrite per INSTRUCTION.
Pipes region (with surrounding-line context, language tag, and
indent-style hints) → `claude --print' → response → replaces region.

Synchronous: blocks until claude responds (typically 2-8 s).  After
replacement, runs `indent-region' to normalize indent per the major
mode's rules — belt-and-suspenders against claude getting indent
slightly wrong.

If claude errors or returns empty, the region is left untouched."
  (interactive "sRewrite: ")
  (unless (use-region-p)
    (user-error "No region selected"))
  (unless (executable-find "claude")
    (user-error "`claude' CLI not found on PATH"))
  (when (string-empty-p (string-trim instruction))
    (user-error "Instruction is empty"))
  (let* ((beg (region-beginning))
         (end (region-end))
         (lang (my/claude-rewrite--language))
         (file (or (buffer-file-name) "(unnamed buffer)"))
         (line-start (line-number-at-pos beg))
         (indent-style (if indent-tabs-mode
                           "tabs"
                         (format "%d spaces" (or tab-width 4))))
         (ctx (my/claude-rewrite--surrounding-context
               beg end my/claude-rewrite-context-lines))
         (input (concat
                 (format "File: %s (line %d)\n" file line-start)
                 (format "Language: %s\n" lang)
                 (format "Indent style: %s\n\n" indent-style)
                 "Instruction: " instruction "\n\n"
                 (when (> (length (car ctx)) 0)
                   (concat "Lines BEFORE the selection (for context only "
                           "— do not modify or output these):\n"
                           (car ctx) "\n"))
                 "Snippet to REPLACE (your output replaces exactly this, "
                 "preserving its leading indentation):\n"
                 (buffer-substring-no-properties beg end)
                 (when (> (length (cdr ctx)) 0)
                   (concat "\n\nLines AFTER the selection (for context "
                           "only — do not modify or output these):\n"
                           (cdr ctx)))))
         (output-buffer (generate-new-buffer " *claude-rewrite*")))
    (message "Asking claude…")
    (unwind-protect
        (let ((exit-code
               (with-temp-buffer
                 (insert input)
                 ;; stderr discarded, not captured: CLI warnings ended up
                 ;; in the replacement text.
                 (call-process-region
                  (point-min) (point-max) "claude" nil
                  (list output-buffer nil) nil
                  "--print"
                  "--append-system-prompt" my/claude-rewrite-system-prompt))))
          (cond
           ((not (zerop exit-code))
            (message "claude exited %d — region untouched (rerun in a shell to see stderr)"
                     exit-code))
           (t
            (let* ((orig (buffer-substring-no-properties beg end))
                   (reply (my/claude-rewrite--strip-fences
                           (with-current-buffer output-buffer
                             (buffer-string)))))
              (setq reply (string-trim-right reply "\n+"))
              (when (string-suffix-p "\n" orig)
                (setq reply (concat reply "\n")))
              (cond
               ((string-empty-p (string-trim reply))
                (message "claude returned empty — region untouched"))
               (t
                (let ((insert-beg beg))
                  (delete-region beg end)
                  (goto-char insert-beg)
                  (insert reply)
                  ;; Code only: `indent-region' mangles markdown/text.
                  (when (derived-mode-p 'prog-mode)
                    (indent-region insert-beg (point)))
                  (message "Rewrote %d → %d chars"
                           (- end beg) (length reply)))))))))
      (when (and output-buffer (buffer-live-p output-buffer))
        (kill-buffer output-buffer)))))

(use-package agent-shell
  :defer t
  :commands (agent-shell
             agent-shell-toggle
             agent-shell-prompt-compose
             agent-shell-send-region
             agent-shell-send-region-to
             agent-shell-send-dwim
             agent-shell-send-file
             agent-shell-send-file-to
             agent-shell-fork
             agent-shell-resume-session
             agent-shell-copy-session-id
             agent-shell-anthropic-start-claude-code
             agent-shell-opencode-start-agent
             agent-shell-google-start-gemini
             agent-shell-openai-start-codex
             agent-shell-goose-start-agent
             agent-shell-kimi-start-agent)
  :init
  ;; The upstream start fn always opens a new buffer; this reuses one.
  (defun my/agent-shell-claude-dwim ()
    "Pop back to this project's live agent shell; start Claude if none."
    (interactive)
    (if (and (featurep 'agent-shell)
             (or (agent-shell-project-buffers) (agent-shell-buffers)))
        (agent-shell-toggle)
      (agent-shell-anthropic-start-claude-code)))
  (with-eval-after-load 'general
    (when (fboundp 'my/leader)
      (my/leader
        "a c"  '(my/agent-shell-claude-dwim              :which-key "agent: Claude (reuse)")
        "a C"   '(agent-shell-anthropic-start-claude-code :which-key "agent: new Claude")
        "a A"   '(agent-shell-opencode-start-agent        :which-key "agent: new opencode")
        ;; Kimi needs only pkgs.kimi-code on PATH (`kimi acp').
        "a k"   '(agent-shell-kimi-start-agent            :which-key "agent: new Kimi")
        "a M-A" '(agent-shell                             :which-key "agent: new (pick…)")
        "a t"   '(agent-shell-toggle                      :which-key "agent: toggle last")
        "a p"   '(agent-shell-prompt-compose              :which-key "agent: compose prompt")
        "a s"  '(agent-shell-send-region                 :which-key "agent: send region")
        "a S"   '(agent-shell-send-region-to              :which-key "agent: send region to…")
        "a d"   '(agent-shell-send-dwim                   :which-key "agent: send dwim")
        ;; C-u picks a project file; from dired, sends the marked files.
        "a b"   '(agent-shell-send-file                   :which-key "agent: send buffer file")
        "a B"   '(agent-shell-send-file-to                :which-key "agent: send buffer file to…")
        "a r"   '(my/claude-rewrite-region                :which-key "rewrite region (claude --print)")
        "a f"   '(agent-shell-fork                        :which-key "agent: fork from here")
        "a R"   '(agent-shell-resume-session              :which-key "agent: resume by id")
        "a i"   '(agent-shell-copy-session-id             :which-key "agent: copy session id"))))
  :config
  ;; Evil `V' ends at BOL of the next line and agent-shell sends that
  ;; line too.  Upstream bug; remove once fixed.
  (defun my/agent-shell--trim-region-overshoot (orig-fn &rest args)
    "Shrink trailing-newline overshoot before ORIG-FN reads the region."
    (if (and (region-active-p)
             (> (region-end) (region-beginning))
             (save-excursion (goto-char (region-end)) (bolp)))
        (let ((orig-mark (mark))
              (orig-point (point)))
          (unwind-protect
              (progn
                (if (> (point) (mark))
                    (goto-char (1- (point)))
                  (set-mark (1- (mark))))
                (activate-mark)
                (apply orig-fn args))
            (set-mark orig-mark)
            (goto-char orig-point)))
      (apply orig-fn args)))
  (dolist (fn '(agent-shell-send-region
                agent-shell-send-region-to
                agent-shell-send-dwim))
    (advice-add fn :around #'my/agent-shell--trim-region-overshoot))

  ;; Project lookup matches each shell's cwd, so SPC a b fails for a
  ;; shell started elsewhere; fall back to all shells.
  (defun my/agent-shell--any-shell-fallback (buffers)
    "Return BUFFERS, or all agent shells when the project has none."
    (or buffers (agent-shell-buffers)))
  (advice-add 'agent-shell-project-buffers :filter-return
              #'my/agent-shell--any-shell-fallback)

  ;; Readline keys.  Bound in evil insert state too, not just the mode
  ;; map: evil's own C-u/C-w would shadow them.
  (defun my/agent-shell-kill-input-backward ()
    "Kill from point backward to the beginning of the current line.
Bash-style C-u — wipes a half-typed prompt back to column 0."
    (interactive)
    (kill-line 0))

  (let ((map agent-shell-mode-map))
    (define-key map (kbd "C-a") #'move-beginning-of-line)
    (define-key map (kbd "C-e") #'move-end-of-line)
    (define-key map (kbd "C-k") #'kill-line)
    (define-key map (kbd "C-u") #'my/agent-shell-kill-input-backward)
    (define-key map (kbd "C-w") #'backward-kill-word))

  (with-eval-after-load 'evil
    (evil-define-key 'insert agent-shell-mode-map
      (kbd "C-a") #'move-beginning-of-line
      (kbd "C-e") #'move-end-of-line
      (kbd "C-k") #'kill-line
      (kbd "C-u") #'my/agent-shell-kill-input-backward
      (kbd "C-w") #'backward-kill-word)
    (evil-define-key 'normal agent-shell-mode-map
      (kbd "C-a") #'move-beginning-of-line
      (kbd "C-e") #'move-end-of-line))

  ;; agent-shell calls `completion-at-point' directly (on `/'); send
  ;; it to company, not the *Completions* buffer.
  (defun my/agent-shell-prefer-company ()
    "Make completion in this agent-shell buffer use company's overlay.
Specifically:
  - require + enable company here: agent-shell-mode derives from
    neither prog-mode nor text-mode, so the global hooks never load
    company — without this, a fresh daemon going straight into
    agent-shell hits void-function `company-complete' on `/'
  - lower `company-minimum-prefix-length' to 1 (popup on first char)
  - `company-idle-delay' 0.2 — debounces typing.  An earlier version
    used 0.0 (instant) but every keystroke synchronously called
    agent-shell's capf, which queries the agent over ACP — net result
    was per-character lag.  200ms still feels instant for the slash
    trigger but coalesces fast typing into one capf call.
  - disable `completion-auto-help' (no auto *Completions* buffer)
  - rewire `completion-in-region-function' to invoke company,
    catching paths my [remap completion-at-point] doesn't reach
    (e.g. when agent-shell calls `completion-in-region' directly)."
    (require 'company)
    (company-mode 1)
    (setq-local company-minimum-prefix-length 1
                company-idle-delay 0.2
                completion-auto-help nil
                completion-in-region-function
                (lambda (&rest _) (company-complete))))
  (add-hook 'agent-shell-mode-hook #'my/agent-shell-prefer-company)
  (define-key agent-shell-mode-map [remap completion-at-point] #'company-complete))

(provide 'config-llm)
;;; config-llm.el ends here
