;;; init-lsp.el --- lsp configuration -*- lexical-binding: t; -*-

;;;; C#

(use-package csharp-mode
  :ensure t
  :mode "\\.cs\\'"
  :hook (csharp-mode . eglot-ensure))

(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               '((csharp-mode csharp-ts-mode) . ("csharp-ls"))))

;; Explicit signature/documentation popup, without automatic child frames.
(use-package eldoc-box
  :ensure t
  :after eglot
  :bind (:map eglot-mode-map
              ("C-S-SPC" . eldoc-box-help-at-point)))

(provide 'init-lsp)
;;; init-lsp.el ends here
