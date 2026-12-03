;;; init-ui.el --- ui configuration -*- lexical-binding: t; -*-

;;;; Appearance and ergonomics

(use-package modus-themes
  :ensure t
  :config
  (unless custom-enabled-themes
    (load-theme 'modus-operandi t)))

(use-package nerd-icons
  :ensure t)

(use-package nerd-icons-completion
  :ensure t
  :after marginalia
  :config
  (nerd-icons-completion-mode 1)
  (add-hook 'marginalia-mode-hook #'nerd-icons-completion-marginalia-setup)
  (when marginalia-mode
    (nerd-icons-completion-marginalia-setup)))

(provide 'init-ui)
;;; init-ui.el ends here
