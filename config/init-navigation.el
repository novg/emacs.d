;;; init-navigation.el --- navigation configuration -*- lexical-binding: t; -*-

(use-package avy
  :ensure t
  :bind ("C-c j" . avy-goto-char-timer))

(use-package expand-region
  :ensure t
  :bind ("C-c e" . er/expand-region))

(use-package ace-window
  :ensure t
  :bind ("M-o" . ace-window)
  :custom
  (aw-scope 'frame))

;; Move window dividers in the direction of the arrow keys.
(defun my/window-move-edge (delta horizontal)
  "Move a divider of the selected window by DELTA.
When HORIZONTAL is non-nil, move a vertical divider; otherwise
move a horizontal divider. Prefer the right or bottom edge."
  (let* ((window (selected-window))
         (direction (if horizontal 'right 'below)))
    (if (window-in-direction direction window)
        (adjust-window-trailing-edge window delta horizontal)
      (window-resize window (- delta) horizontal))))

(global-set-key (kbd "C-S-<left>")
                (lambda () (interactive)
                  (my/window-move-edge -1 t)))
(global-set-key (kbd "C-S-<right>")
                (lambda () (interactive)
                  (my/window-move-edge 1 t)))
(global-set-key (kbd "C-S-<up>")
                (lambda () (interactive)
                  (my/window-move-edge -1 nil)))
(global-set-key (kbd "C-S-<down>")
                (lambda () (interactive)
                  (my/window-move-edge 1 nil)))

(use-package wgrep
  :ensure t
  :commands (wgrep-change-to-wgrep-mode))

(provide 'init-navigation)
;;; init-navigation.el ends here
