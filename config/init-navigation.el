;;; init-navigation.el --- navigation configuration -*- lexical-binding: t; -*-

(use-package avy
  :ensure t
  :bind ("C-c j" . avy-goto-char-timer))

(use-package expand-region
  :ensure t
  :bind ("C-c e" . er/expand-region))

(use-package ace-window
  :ensure t
  :bind ("C-c w" . ace-window))

(use-package wgrep
  :ensure t
  :commands (wgrep-change-to-wgrep-mode))

(provide 'init-navigation)
;;; init-navigation.el ends here
