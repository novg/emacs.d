;;; init-markdown.el --- markdown configuration -*- lexical-binding: t; -*-

;;;; Editing and documentation

(use-package markdown-mode
  :ensure t
  :mode (("\\.md\\'" . markdown-mode)
         ("\\.markdown\\'" . markdown-mode))
  :custom
  (markdown-fontify-code-blocks-natively t)
  (markdown-command "pandoc --from=gfm --to=html5 --standalone --highlight-style=tango"))

;; Start the preview on demand, rather than opening a browser for every .md.
(with-eval-after-load 'eglot
  (add-to-list 'eglot-server-programs
               '((markdown-mode gfm-mode) . ("mpls" "--theme" "light" "--code-style" "github"))))

(defun my/markdown-preview ()
  "Start mpls via Eglot or reopen the current Markdown preview."
  (interactive)
  (require 'eglot)
  (unless (executable-find "mpls")
    (user-error "Install mpls via mise first"))
  (unless buffer-file-name
    (user-error "Save the Markdown document to a file first"))
  (if-let ((server (eglot-current-server)))
      (jsonrpc-request server :workspace/executeCommand
                       '(:command "open-preview"))
    (call-interactively #'eglot)))

(with-eval-after-load 'markdown-mode
  (define-key markdown-mode-map (kbd "C-c m") #'my/markdown-preview))

(provide 'init-markdown)
;;; init-markdown.el ends here
