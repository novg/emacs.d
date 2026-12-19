;;; init-editing.el --- editing configuration -*- lexical-binding: t; -*-

(use-package undo-fu
  :ensure t
  :bind (("C-c u" . undo-fu-only-undo)
         ("C-c r" . undo-fu-only-redo)))

(use-package undo-fu-session
  :ensure t
  :after undo-fu
  :demand t
  :custom
  (undo-fu-session-directory
   (expand-file-name "undo/" my/cache-directory))
  :config
  (make-directory undo-fu-session-directory t)
  (undo-fu-session-global-mode 1))

(use-package indent-bars
  :ensure t
  :hook (prog-mode . indent-bars-mode))

(use-package rainbow-delimiters
  :ensure t
  :hook (prog-mode . rainbow-delimiters-mode))

(use-package emacs-everywhere
  :ensure t
  :autoload emacs-everywhere
  :commands emacs-everywhere-check-health
  :custom
  (emacs-everywhere-major-mode-function #'markdown-mode))

;;;; Built-in editing and workspace tools

(winner-mode 1)
(repeat-mode 1)

(setq save-place-file (expand-file-name "places" my/cache-directory))
(save-place-mode 1)

;; Do not enable automatic pairing in agent prompts or terminal buffers.
(add-hook 'prog-mode-hook #'electric-pair-local-mode)
(show-paren-mode 1)

(when (display-graphic-p)
  (pixel-scroll-precision-mode 1))

(tab-bar-mode 1)

(provide 'init-editing)
;;; init-editing.el ends here
