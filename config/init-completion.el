;;; init-completion.el --- completion configuration -*- lexical-binding: t; -*-

;;;; Completion and navigation

(use-package savehist
  :ensure nil
  :init
  (setq savehist-file (expand-file-name "history" my/cache-directory))
  (savehist-mode 1))

(use-package recentf
  :ensure nil
  :init
  (setq recentf-save-file (expand-file-name "recentf" my/cache-directory)
        recentf-max-saved-items 200)
  (recentf-mode 1))

(use-package vertico
  :ensure t
  :init (vertico-mode 1)
  :config
  ;; PGTK input events can interrupt the first candidate computation.
  ;; Keep later updates interruptible, including large project searches.
  (defun my/vertico-initial-update (orig &optional interruptible)
    "Ensure the initial Vertico computation completes on PGTK."
    (funcall orig
             (unless (and (eq window-system 'pgtk)
                          (not (consp vertico--input)))
               interruptible)))
  (advice-add 'vertico--update :around #'my/vertico-initial-update))

(use-package orderless
  :ensure t
  :custom
  (completion-styles '(orderless basic))
  (completion-category-defaults nil)
  (completion-category-overrides '((file (styles partial-completion)))))

;; Install the integration before either client can check for it.
(use-package embark-consult
  :ensure t
  :defer t
  :hook (embark-collect-mode . consult-preview-at-point-mode))

(use-package consult
  :ensure t
  :bind (("C-x b" . consult-buffer)
         ("C-s" . consult-line)
         ("M-g g" . consult-goto-line)
         ("M-g i" . consult-imenu)
         ("M-g e" . consult-compile-error)
         ("M-y" . consult-yank-pop)
         ("C-c s r" . consult-ripgrep)
         ("C-c s f" . consult-find)
         ("C-c s h" . consult-history)))

(use-package marginalia
  :ensure t
  :init (marginalia-mode 1))

(use-package embark
  :ensure t
  :bind (("C-." . embark-act)
         ("C-;" . embark-dwim))
  :init (setq prefix-help-command #'embark-prefix-help-command))

;;;; In-buffer completion

(use-package corfu
  :ensure t
  :custom
  (corfu-auto t)
  (corfu-auto-delay 0.2)
  (corfu-auto-prefix 2)
  (corfu-cycle t)
  :hook (prog-mode . corfu-mode))

(use-package cape
  :ensure t
  :init
  (add-hook 'completion-at-point-functions #'cape-file t)
  (add-hook 'completion-at-point-functions #'cape-dabbrev t))

(provide 'init-completion)
;;; init-completion.el ends here
