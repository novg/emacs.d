;;; init-agents.el --- agents configuration -*- lexical-binding: t; -*-

;;;; Agents

(defconst my/codex-program
  (or (executable-find "codex")
      "codex")
  "Host-native Codex executable.")

(defconst my/claude-program
  (or (executable-find "claude") "claude")
  "Host-native Claude Code executable.")

(use-package codex
  :vc (:url "https://github.com/benthamite/codex" :rev :newest)
  :after eat
  :custom
  (codex-program my/codex-program)
  (codex-terminal-backend 'app-server)
  :bind-keymap
  ("C-c x" . codex-command-map))

(use-package claude-code-ide
  :vc (:url "https://github.com/manzaltu/claude-code-ide.el" :rev :newest)
  :after eat
  :custom
  (claude-code-ide-cli-path my/claude-program)
  (claude-code-ide-terminal-backend 'eat)
  :bind
  ("C-c C-'" . claude-code-ide-menu)
  :config
  (claude-code-ide-emacs-tools-setup))

;; Experimental ACP client; keep the existing specialized clients.
(use-package agent-shell
  :ensure t
  :commands (agent-shell)
  :bind ("C-c a" . agent-shell))

;; Isolate Codex ACP from the ChatGPT Desktop account and session store.
(with-eval-after-load 'agent-shell-openai
  (setq agent-shell-openai-codex-environment
        (cons (concat "CODEX_HOME=" (expand-file-name "~/.codex-cli"))
              (seq-remove
               (lambda (entry)
                 (if (consp entry)
                     (equal (car entry) "CODEX_HOME")
                   (string-prefix-p "CODEX_HOME=" entry)))
               agent-shell-openai-codex-environment))))

;; Use Model Studio credentials from the host environment for Qwen ACP.
;; Keep the key out of the Emacs configuration and resolve it lazily.
(with-eval-after-load 'agent-shell-qwen
  (setq agent-shell-qwen-authentication
        (agent-shell-qwen-make-authentication
         :openai-api-key
         (lambda () (getenv "DASHSCOPE_API_KEY")))))

;; Central list of Agent Shell sessions.  Load only when requested.
(use-package agent-shell-manager
  :vc (:url "https://github.com/jethrokuan/agent-shell-manager" :rev :newest)
  :bind ("C-c A" . agent-shell-manager-toggle)
  :custom
  (agent-shell-manager-side 'bottom)
  (agent-shell-manager-transient t)
  :config
  ;; Manager still reads legacy ACP session fields and passes an obsolete
  ;; prefix argument to agent-shell.  Keep compatibility fixes local.
  (defun my/agent-shell-manager-model (original buffer)
    "Prefer the same model and reasoning level as the Agent Shell header."
    (or (when (and (buffer-live-p buffer)
                   (fboundp 'agent-shell-get-model-name))
          (with-current-buffer buffer
            (when (bound-and-true-p agent-shell--state)
              (when-let* ((model (agent-shell-get-model-name agent-shell--state)))
                (if-let* ((level (and (fboundp 'agent-shell-get-thought-level-name)
                                     (agent-shell-get-thought-level-name
                                      agent-shell--state))))
                    (format "%s (%s)" model level)
                  model)))))
        (funcall original buffer)))

  (defun my/agent-shell-manager-mode (original buffer)
    "Prefer the current ACP mode over legacy session fields."
    (or (when (and (buffer-live-p buffer)
                   (fboundp 'agent-shell-get-mode-name))
          (with-current-buffer buffer
            (when (bound-and-true-p agent-shell--state)
              (agent-shell-get-mode-name agent-shell--state))))
        (funcall original buffer)))

  (defun my/agent-shell-manager-new ()
    "Create a new session in the selected agent's project."
    (interactive)
    (let* ((buffer (tabulated-list-get-id))
           (directory (if (buffer-live-p buffer)
                          (buffer-local-value 'default-directory buffer)
                        default-directory)))
      ;; The manager row is metadata, not context for the new prompt.
      (let ((default-directory directory)
            (agent-shell-context-sources nil))
        (agent-shell-new-shell))
      (if agent-shell-manager-transient
          (agent-shell-manager--hide-window)
        (agent-shell-manager-refresh))))

  (unless (advice-member-p #'my/agent-shell-manager-model
                           'agent-shell-manager--get-model-id)
    (advice-add 'agent-shell-manager--get-model-id :around
                #'my/agent-shell-manager-model))
  (unless (advice-member-p #'my/agent-shell-manager-mode
                           'agent-shell-manager--get-session-mode)
    (advice-add 'agent-shell-manager--get-session-mode :around
                #'my/agent-shell-manager-mode))
  (define-key agent-shell-manager-mode-map (kbd "c")
              #'my/agent-shell-manager-new))

;; Permission menus replace the inline ACP permission card.
(use-package agent-shell-permission-transient
  :vc (:url "https://github.com/Jamie-Cui/agent-shell-permission-transient"
       :rev "main")
  :after agent-shell
  :demand t
  :bind (:map agent-shell-mode-map
              ("C-c C-p" . agent-shell-permission-transient-menu))
  :config
  ;; Agent Shell emits permission-request only for its inline responder.
  ;; Notify once when the transient responder actually queues a request.
  (defun my/agent-permission-transient-notify (original permission shell-buffer)
    "Preserve desktop notifications for newly queued permissions."
    (let* ((id (agent-shell-permission-transient--permission-id permission))
           (existing (agent-shell-permission-transient--find shell-buffer id))
           (result (funcall original permission shell-buffer)))
      (when (and result (not existing)
                 (fboundp 'my/agent-notifications-send))
        (my/agent-notifications-send shell-buffer
                                     "Агент ожидает разрешения"
                                     'critical 0))
      result))

  (unless (advice-member-p #'my/agent-permission-transient-notify
                           'agent-shell-permission-transient--enqueue)
    (advice-add 'agent-shell-permission-transient--enqueue :around
                #'my/agent-permission-transient-notify))

  ;; Antigravity uses command_line rather than command.  Use the same
  ;; ACP data as the native permission card, not text from the transcript.
  (defun my/agent-permission-heading (original)
    "Show the requested operation and reported paths without truncation."
    (let ((request agent-shell-permission-transient--current)
          (tool-call (agent-shell-permission-transient--current-tool-call)))
      (if (not (and request tool-call))
          (funcall original)
        (let* ((raw (map-elt tool-call :raw-input))
               (command
                (if (fboundp 'agent-shell--raw-input-command)
                    (agent-shell--raw-input-command raw)
                  (agent-shell-permission-transient--command-string
                   (or (map-elt raw 'command)
                       (map-elt raw 'command_line)))))
               (title (map-elt tool-call :title))
               (paths
                (delete-dups
                 (delq nil
                       (append
                        (mapcar (lambda (diff) (map-elt diff :file))
                                (append (map-elt tool-call :diffs) nil))
                        (mapcar (lambda (loc) (map-elt loc 'path))
                                (append (map-elt tool-call :locations) nil))
                        (mapcar (lambda (key)
                                  (let ((value (map-elt raw key)))
                                    (and (stringp value) value)))
                                '(filepath fileName path file_path))))))
               (buffer (agent-shell-permission-transient--request-shell-buffer
                        request))
               (index (1+ (or (seq-position
                               agent-shell-permission-transient--queue
                               request #'eq) 0))))
          (concat
           (propertize
            (format "Permission %d/%d · %s · %s"
                    index (agent-shell-permission-transient-pending-count)
                    (or (buffer-name buffer) "Closed session")
                    (or (map-elt tool-call :kind) "tool"))
            'face 'transient-heading)
           "\nDir: "
           (agent-shell-permission-transient--working-directory request)
           "\n"
           (if command
               (concat "Cmd: " command)
             (concat "Action: "
                     (if (and (stringp title) (not (string-empty-p title)))
                         title
                       "No operation description supplied")))
           (if paths
               (concat "\nFiles: " (mapconcat #'identity
                                            (seq-filter #'stringp paths)
                                            "\n       "))
             "")
           (if (map-elt tool-call :diffs)
               "\nDiff: available (v)"
             "")
           (if (and (equal (map-elt tool-call :kind) "execute")
                    (not command))
               (if (and (stringp title) (not (string-empty-p title)))
                   "\nSource: ACP tool title (description only)"
                 "\nCommand not supplied in ACP input; inspect before approving.")
             ""))))))

  (unless (advice-member-p #'my/agent-permission-heading
                           'agent-shell-permission-transient--heading)
    (advice-add 'agent-shell-permission-transient--heading :around
                #'my/agent-permission-heading))

  ;; Select the pending request for the selected shell, rather than
  ;; blocking all other shells behind the first request in the global queue.
  (defun my/agent-permission-select-current-shell (&rest _)
    "Prefer a queued permission belonging to the selected shell window."
    (unless (or (active-minibuffer-window)
                (transient-active-prefix))
      (let* ((buffer (window-buffer (selected-window)))
             (current agent-shell-permission-transient--current)
             (queue agent-shell-permission-transient--queue))
        (unless (and (memq current queue)
                     (eq buffer
                         (agent-shell-permission-transient--request-shell-buffer
                          current)))
          (when-let* ((request
                       (seq-find
                        (lambda (item)
                          (eq buffer
                              (agent-shell-permission-transient--request-shell-buffer
                               item)))
                        queue)))
            (setq agent-shell-permission-transient--current request))))))

  (dolist (function '(agent-shell-permission-transient-menu
                      agent-shell-permission-transient--popup-safe-p))
    (unless (advice-member-p #'my/agent-permission-select-current-shell
                             function)
      (advice-add function :before
                  #'my/agent-permission-select-current-shell)))

  (agent-shell-permission-transient-mode 1))

;; Count queued permissions even when an ACP tool call is already in progress.
(defun my/agent-shell-manager-permissions (original buffer)
  "Combine the manager's native count with the transient queue count."
  (let* ((native (funcall original buffer))
         (queued (if (and (bound-and-true-p agent-shell-permission-transient-mode)
                          (fboundp 'agent-shell-permission-transient--buffer-pending-count))
                     (agent-shell-permission-transient--buffer-pending-count buffer)
                   0)))
    (if (> queued (string-to-number native))
        (propertize (number-to-string queued)
                    'face 'warning 'font-lock-face 'warning)
      native)))

(with-eval-after-load 'agent-shell-manager
  (unless (advice-member-p #'my/agent-shell-manager-permissions
                           'agent-shell-manager--count-pending-permissions)
    (advice-add 'agent-shell-manager--count-pending-permissions :around
                #'my/agent-shell-manager-permissions)))

;; Use the local proxy wrapper only for Antigravity ACP.
(with-eval-after-load 'agent-shell-antigravity
  (setq agent-shell-antigravity-acp-command
        (list (expand-file-name "~/.local/bin/agy-proxy") "acp")))

(provide 'init-agents)
;;; init-agents.el ends here
