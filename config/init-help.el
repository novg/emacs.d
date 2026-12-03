;;; init-help.el --- help configuration -*- lexical-binding: t; -*-

(use-package which-key
  :ensure nil
  :custom (which-key-idle-delay 0.5)
  :config (which-key-mode 1))

(use-package helpful
  :ensure t
  :bind (("C-h f" . helpful-callable)
         ("C-h v" . helpful-variable)
         ("C-h k" . helpful-key)
         ("C-h x" . helpful-command)))

(provide 'init-help)
;;; init-help.el ends here
