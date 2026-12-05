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

;; Use the local proxy wrapper only for Antigravity ACP.
(with-eval-after-load 'agent-shell-antigravity
  (setq agent-shell-antigravity-acp-command
        (list (expand-file-name "~/.local/bin/agy-proxy") "acp")))

(provide 'init-agents)
;;; init-agents.el ends here
