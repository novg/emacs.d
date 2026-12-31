;;; init-lsp.el --- lsp configuration -*- lexical-binding: t; -*-

;;;; C#

(defun my/csharp-eglot-ensure ()
  "Start Eglot for recognized C# projects, excluding generated metadata."
  (when (and buffer-file-name
             (project-current nil)
             (not (file-in-directory-p
                   buffer-file-name
                   (expand-file-name "MetadataAsSource/"
                                     temporary-file-directory)))
             (locate-dominating-file
              (file-name-directory buffer-file-name)
              (lambda (directory)
                (directory-files directory nil
                                 "\\.\\(?:csproj\\|sln\\|slnx\\)\\'"))))
    (eglot-ensure)))

(defun my/csharp-ts-defun-setup ()
  "Navigate C# definitions rather than local variable declarations."
  (setq-local treesit-defun-type-regexp
              (rx string-start
                  (or "class_declaration"
                      "struct_declaration"
                      "interface_declaration"
                      "record_declaration"
                      "enum_declaration"
                      "method_declaration"
                      "constructor_declaration"
                      "property_declaration"
                      "local_function_statement")
                  string-end)))

(use-package csharp-mode
  :ensure t
  :mode "\\.cs\\'"
  :hook ((csharp-mode csharp-ts-mode) . my/csharp-eglot-ensure)
  :init
  (require 'treesit)
  (setf (alist-get 'csharp-mode major-mode-remap-alist)
        (when (and (treesit-available-p)
                   (treesit-language-available-p 'c-sharp))
          'csharp-ts-mode))
  (add-hook 'csharp-ts-mode-hook #'my/csharp-ts-defun-setup))

(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               '((csharp-mode csharp-ts-mode)
                 . ("roslyn-language-server"
                    "--stdio"
                    "--autoLoadProjects")))
  (keymap-set eglot-mode-map "M-g I" #'eglot-find-implementation)
  (keymap-set eglot-mode-map "M-g t" #'eglot-find-typeDefinition)
  (keymap-set eglot-mode-map "C-c l a" #'refactor)
  (keymap-set eglot-mode-map "C-c l r" #'refactor-rename)
  (keymap-set eglot-mode-map "C-c l f" #'eglot-format))

;; Explicit signature/documentation popup, without automatic child frames.
(use-package eldoc-box
  :ensure t
  :after eglot
  :bind (:map eglot-mode-map
              ("C-S-SPC" . eldoc-box-help-at-point)))

(provide 'init-lsp)
;;; init-lsp.el ends here
