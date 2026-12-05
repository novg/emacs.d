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
  (agent-shell-manager-transient t))

;; Use the local proxy wrapper only for Antigravity ACP.
(with-eval-after-load 'agent-shell-antigravity
  (setq agent-shell-antigravity-acp-command
        (list (expand-file-name "~/.local/bin/agy-proxy") "acp")))

(provide 'init-agents)
;;; init-agents.el ends here
