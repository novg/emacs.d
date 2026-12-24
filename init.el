;;; init.el --- Host-native Emacs configuration -*- lexical-binding: t; -*-

(add-to-list 'load-path
             (expand-file-name "config" user-emacs-directory))

(require 'init-core)
(require 'init-completion)
(require 'init-ui)
(require 'init-dired)
(require 'init-modeline)
(require 'init-help)
(require 'init-diff-hl)
(require 'init-markdown)
(require 'init-navigation)
(require 'init-keyboard)
(require 'init-editing)
(require 'init-git)
(require 'init-blame)
(require 'init-terminal)
(require 'init-eshell)
(require 'init-lsp)
(require 'init-agents)
(require 'init-agent-notifications)
(require 'init-docs)
(require 'init-packages)
(require 'init-tasks)

(use-package restclient
  :ensure t
  :mode ("\\.http\\'" . restclient-mode))


(use-package grpclient
  :ensure t
  :mode ("\\.grpc\\'" . grpclient-mode))

(provide 'init)
;;; init.el ends here
