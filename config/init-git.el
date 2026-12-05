;;; init-git.el --- git configuration -*- lexical-binding: t; -*-

;;;; Git

(use-package magit
  :ensure t
  :bind ("C-x g" . magit-status))

;; Built-in visual diff and three-way merge.
(use-package ediff
  :ensure nil
  :custom
  (ediff-window-setup-function #'ediff-setup-windows-plain)
  (ediff-split-window-function #'split-window-horizontally))

(provide 'init-git)
;;; init-git.el ends here
