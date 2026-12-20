;;; init-ui.el --- ui configuration -*- lexical-binding: t; -*-

;;;; Appearance and ergonomics

(use-package modus-themes
  :ensure t
  :config
  (unless custom-enabled-themes
    (load-theme 'modus-operandi t)))

(require 'tooltip)
(require 'color)

(defface my/ui-tooltip-frame-colors '((t nil))
  "Leave the tooltip frame colors to its explicit parameters.")

(defun my/ui-show-pgtk-tooltip (show text &optional echo text-face default-face)
  "Style the tooltip for the frame where SHOW will display it."
  (if (or echo (not (eq (window-system) 'pgtk)))
      (funcall show text echo text-face default-face)
    (let* ((background (color-lighten-name
                        (face-background 'default nil t)
                        (if (eq (frame-parameter nil 'background-mode) 'dark)
                            8 -4)))
           (foreground (face-foreground 'default nil t))
           (family (face-attribute 'default :family nil t))
           (use-system-tooltips nil)
           (tooltip-frame-parameters (copy-tree tooltip-frame-parameters)))
      (setf (alist-get 'internal-border-width tooltip-frame-parameters) 12
            (alist-get 'border-width tooltip-frame-parameters) 1
            (alist-get 'background-color tooltip-frame-parameters) background
            (alist-get 'foreground-color tooltip-frame-parameters) foreground
            (alist-get 'border-color tooltip-frame-parameters) foreground)
      (funcall show text echo
               (or text-face
                   (list :inherit 'default :height 1.0 :family family
                         :background background :foreground foreground))
               (or default-face 'my/ui-tooltip-frame-colors)))))

(advice-add 'tooltip-show :around #'my/ui-show-pgtk-tooltip)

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
