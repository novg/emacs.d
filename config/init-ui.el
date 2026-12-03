;;; init-ui.el --- ui configuration -*- lexical-binding: t; -*-

;;;; Appearance and ergonomics

(use-package modus-themes
  :ensure t
  :config
  (unless custom-enabled-themes
    (load-theme 'modus-operandi t)))

;; Use Emacs-rendered tooltips on PGTK (native Wayland).
(when (eq window-system 'pgtk)
  (require 'tooltip)
  (require 'color)
  (setq use-system-tooltips nil)
  (defun my/ui-style-tooltips (&rest _)
    "Match native tooltip colors to the active theme."
    (let ((background
           (color-lighten-name
            (face-background 'default nil t)
            (if (eq (frame-parameter nil 'background-mode) 'dark)
                8 -4))))
      (set-face-attribute 'tooltip nil
                          :inherit 'default
                          :background background
                          :foreground (face-foreground 'default nil t)
                          :family (face-attribute 'default :family nil t)
                          :height 1.0)
      ;; On PGTK the internal border acts as padding, not an outline.
      (set-face-attribute 'internal-border nil :background background)
      (setf (alist-get 'internal-border-width tooltip-frame-parameters) 12
            (alist-get 'border-width tooltip-frame-parameters) 1)))
  (add-hook 'enable-theme-functions #'my/ui-style-tooltips)
  (add-hook 'disable-theme-functions #'my/ui-style-tooltips)
  (my/ui-style-tooltips))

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
