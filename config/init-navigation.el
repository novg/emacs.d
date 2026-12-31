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
  ;; Temporary Emacs 31.1 workaround: the upstream regexp matches a bare
  ;; hyphen instead of the expanded file marker "[-]", so visiting a tag
  ;; opens its directory instead of the file. Remove when fixed upstream.
  (when (string= emacs-version "31.1")
    (defun speedbar-files-line-directory (&optional depth)
      "Retrieve the file or directory associated with the current line."
      (save-excursion
        (save-match-data
          (unless depth
            (beginning-of-line)
            (looking-at "^\\([0-9]+\\):")
            (setq depth (string-to-number (match-string 1))))
          (let ((directory nil))
            (setq depth (1- depth))
            (while (/= depth -1)
              (unless (re-search-backward (format "^%d:" depth) nil t)
                (error "Error building filename of tag"))
              (cond
               ((looking-at "[0-9]+:\\s-*<->\\s-+\\([^\n]+\\)")
                (setq directory (concat (speedbar-line-text)
                                        "/" directory)))
               ((looking-at "[0-9]+:\\s-*\\[-\\]\\s-+\\([^\n]+\\)")
                (setq directory (speedbar-line-text))))
              (setq depth (1- depth)))
            (when (and directory
                       (string-match (concat speedbar-indicator-regex "$")
                                     directory))
              (setq directory (substring directory 0 (match-beginning 0))))
            (concat default-directory directory))))))
  (define-key speedbar-mode-map (kbd "m")
              #'speedbar-change-initial-expansion-list)
  (speedbar-add-supported-extension ".cs"))

(use-package wgrep
  :ensure t
  :commands (wgrep-change-to-wgrep-mode))

(provide 'init-navigation)
;;; init-navigation.el ends here
