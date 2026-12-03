;;; init-ui.el --- ui configuration -*- lexical-binding: t; -*-

;;;; Appearance and ergonomics

(use-package modus-themes
  :ensure t
  :config
  (unless custom-enabled-themes
    (load-theme 'modus-operandi t)))

;; Use native Emacs tooltips so text faces and padding are respected.
(require 'tooltip)
(setq use-system-tooltips nil)
(when (boundp 'x-gtk-use-system-tooltips)
  (setq x-gtk-use-system-tooltips nil))

(defun my/ui-style-tooltips (&rest _)
  "Style native tooltips to match the active theme."
  (let* ((background (face-background 'default nil t))
         (foreground (face-foreground 'default nil t))
         (border (or (face-foreground 'shadow nil t) foreground)))
    (set-face-attribute 'tooltip nil
                        :inherit 'default
                        :background background
                        :foreground foreground
                        :family (face-attribute 'default :family nil t)
                        :height 1.0
                        :weight 'normal)
    (setf (alist-get 'internal-border-width tooltip-frame-parameters) 16
          (alist-get 'border-width tooltip-frame-parameters) 2
          (alist-get 'border-color tooltip-frame-parameters) border)
    ;; Native tooltips may be drawn as a frame with an internal border.
    ;; Give that border the theme background so it acts as padding.
    (setf (alist-get 'internal-border-color tooltip-frame-parameters)
          background)))

(add-hook 'enable-theme-functions #'my/ui-style-tooltips)
(add-hook 'disable-theme-functions #'my/ui-style-tooltips)
(my/ui-style-tooltips)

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
