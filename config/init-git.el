;;; init-git.el --- git configuration -*- lexical-binding: t; -*-

;;;; Git

(use-package magit
  :ensure t
  :bind ("C-x g" . magit-status))

(provide 'init-git)
;;; init-git.el ends here
