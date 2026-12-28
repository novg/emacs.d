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
  ;; PGTK input events can interrupt candidate computation even while typing.
  ;; Keep updates interruptible on other graphical backends and in terminals.
  (defun my/vertico-update-pgtk (orig &optional interruptible)
    "Ensure Vertico candidate computation completes on PGTK."
    (funcall orig
             (unless (eq window-system 'pgtk)
               interruptible)))
  (advice-add 'vertico--update :around #'my/vertico-update-pgtk))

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
  :init
  ;; Ensure the lazy-loaded compilation command is interactive.
  (autoload 'consult-compile-error "consult-compile" nil t)
  (setq xref-show-xrefs-function #'consult-xref
        xref-show-definitions-function #'consult-xref)
  :bind (("C-x b" . consult-buffer)
         ("M-g g" . consult-goto-line)
         ("M-g i" . consult-imenu)
         ("M-g e" . consult-compile-error)
         ("M-g f" . consult-flymake)
         ("M-y" . consult-yank-pop)
         ("C-c s l" . consult-line)
         ("C-c s L" . consult-line-multi)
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
  :hook (prog-mode . corfu-mode)
  :config
  ;; Recheck this workaround after updating Corfu since corfu--update is internal.
  (defun my/corfu-update-uninterruptibly (orig &optional _interruptible)
    "Call ORIG without letting pending input interrupt candidate updates."
    (funcall orig nil))
  (advice-add 'corfu--update :around #'my/corfu-update-uninterruptibly)

  ;; Blamer annotations distort posn-at-point coordinates at end of line.
  ;; Recheck these internal APIs after updating Corfu or Blamer.
  (defun my/blamer-before-corfu (&rest _)
    "Clear Blamer annotation before displaying Corfu."
    (when (bound-and-true-p blamer-mode)
      (blamer--clear-overlay)))

  (defun my/blamer-inhibit-during-corfu (orig &rest args)
    "Suppress Blamer rendering while the Corfu frame is visible."
    (unless (and (boundp 'corfu--frame)
                 (frame-live-p corfu--frame)
                 (frame-visible-p corfu--frame))
      (apply orig args)))

  (advice-add 'corfu--exhibit :before #'my/blamer-before-corfu)

  (with-eval-after-load 'blamer
    (advice-add 'blamer--try-render :around
                #'my/blamer-inhibit-during-corfu)))

(use-package cape
  :ensure t
  :init
  (add-hook 'completion-at-point-functions #'cape-file t)
  (add-hook 'completion-at-point-functions #'cape-dabbrev t))

(provide 'init-completion)
;;; init-completion.el ends here
