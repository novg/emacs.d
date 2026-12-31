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

(use-package popper
  :ensure t
  :demand t
  :bind (("C-`"   . popper-toggle)
         ("M-`"   . popper-cycle)
         ("C-M-`" . popper-toggle-type))
  :custom
  (popper-reference-buffers
   '("\\*Messages\\*"
     help-mode
     helpful-mode
     compilation-mode))
  (popper-display-control t)
  :config
  (popper-mode 1)
  (popper-echo-mode 1)

  (defun my/popper-remember-height (&rest _)
    "Remember the height of the first open popup before toggling."
    (when-let* ((win (caar popper-open-popup-alist))
                ((window-live-p win)))
      (setq popper-window-height
            (window-total-height win))))

  (advice-add 'popper-toggle :before
              #'my/popper-remember-height))

;; Built-in Speedbar; keep the existing Dired Sidebar independent.
(use-package speedbar
  :ensure nil
  :commands (speedbar speedbar-get-focus)
  :config
  (setq speedbar-show-unknown-files t
        speedbar-use-images nil)
  ;; Side-window support was added in Emacs 31.1.
  (when (boundp 'speedbar-prefer-window)
    (setq speedbar-prefer-window t
          speedbar-window-side 'left
          speedbar-window-default-width 35
          speedbar-window-max-width 60
          speedbar-window-dedicated-window t))
  (speedbar-add-supported-extension ".cs"))

(use-package wgrep
  :ensure t
  :commands (wgrep-change-to-wgrep-mode))

(provide 'init-navigation)
;;; init-navigation.el ends here
