;;; init-blame.el --- Current-line Git blame -*- lexical-binding: t; -*-

(require 'button)
(require 'goto-addr)
(require 'subr-x)

(defun my/blame-committed-p (hash)
  "Return non-nil for a real Git commit HASH."
  (and (stringp hash)
       (string-match-p (rx string-start (repeat 7 64 hex-digit) string-end) hash)
       (not (string-match-p (rx string-start (+ "0") string-end) hash))))

(defun my/blame-tooltip (info)
  "Show a short, noninteractive tooltip; click for full details."
  (format "%s\n%s %s\n%s\n%s\n\nMouse-1: details and links; Mouse-3: Magit"
          (or (plist-get info :raw-commit-author)
              (plist-get info :commit-author) "")
          (or (plist-get info :commit-date) "")
          (or (plist-get info :commit-time) "")
          (or (plist-get info :commit-hash) "")
          (or (plist-get info :commit-message) "")))

(defun my/blame-show-magit (info)
  "Open the blamed commit INFO in Magit."
  (let ((hash (plist-get info :commit-hash)))
    (if (my/blame-committed-p hash)
        (progn (require 'magit) (magit-show-commit hash))
      (message "This line has no committed revision"))))

(defun my/blame-details-buffer (info)
  "Build a read-only buffer with full commit metadata and links."
  (let ((hash (plist-get info :commit-hash))
        (directory default-directory))
    (when (my/blame-committed-p hash)
      (let ((details
             (with-temp-buffer
               (let ((default-directory directory))
                 (when (eq 0 (process-file "git" nil t nil "show" "-s"
                                            "--format=%an%n%aI%n%H%n%n%B" hash))
                   (buffer-string))))))
        (when details
          (with-current-buffer (get-buffer-create "*Git Blame Details*")
            (let ((inhibit-read-only t))
              (erase-buffer)
              (special-mode)
              (setq default-directory directory)
              (setq-local truncate-lines nil)
              (visual-line-mode 1)
              (insert-text-button "Open commit in Magit"
                                  'action (lambda (_)
                                            (my/blame-show-magit info))
                                  'follow-link t)
              (insert "    ")
              (insert-text-button "Close (q)" 'action
                                  (lambda (_) (quit-window))
                                  'follow-link t)
              (insert "\n\n" details)
              (goto-address-mode 1)
              (font-lock-ensure)
              (local-set-key (kbd "<escape>") #'quit-window)
              (goto-char (point-min)))
            (current-buffer)))))))

(defun my/blame-show-details (info)
  "Open commit details in an ordinary side window."
  (if-let ((buffer (my/blame-details-buffer info)))
      (let ((window (display-buffer-in-side-window
                     buffer '((side . bottom) (slot . 0)
                              (window-height . 0.35)))))
        (when (window-live-p window)
          (set-window-start window 1)
          (select-window window)))
    (message "No committed revision available")))

(use-package blamer
  :ensure t
  :demand t
  :custom
  (blamer-idle-time 0.5)
  (blamer-type 'visual)
  (blamer-view 'overlay)
  (blamer-min-offset 4)
  (blamer-prettify-time-p t)
  (blamer-author-formatter "  %s")
  (blamer-datetime-formatter " (%s)")
  (blamer-commit-formatter " · %s")
  (blamer-max-commit-message-length 100)
  (blamer-smart-background-p nil)
  (blamer-tooltip-function #'my/blame-tooltip)
  (blamer-show-avatar-p nil)
  (blamer-bindings '(("<mouse-1>" . my/blame-show-details)
                     ("<mouse-3>" . my/blame-show-magit)))
  :custom-face
  (blamer-face ((t :inherit shadow :background unspecified :slant italic)))
  :config
  (global-blamer-mode 1))

(provide 'init-blame)
;;; init-blame.el ends here
