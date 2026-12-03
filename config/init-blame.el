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
  "Show commit metadata on hover; links are available on click."
  (format "%s\n%s %s\n%s\n%s\n\nMouse-1: details and links; Mouse-3: Magit"
          (or (plist-get info :raw-commit-author)
              (plist-get info :commit-author) "")
          (or (plist-get info :commit-date) "")
          (or (plist-get info :commit-time) "")
          (or (plist-get info :commit-hash) "")
          (or (plist-get info :raw-commit-message)
              (plist-get info :commit-message) "")))

(defun my/blame-show-magit (info)
  "Open the blamed commit INFO in Magit."
  (let ((hash (plist-get info :commit-hash)))
    (if (my/blame-committed-p hash)
        (progn (require 'magit) (magit-show-commit hash))
      (message "This line has no committed revision"))))

(defun my/blame-show-details (info)
  "Display full commit message and clickable URLs for INFO."
  (let ((hash (plist-get info :commit-hash))
        (directory default-directory))
    (if (not (my/blame-committed-p hash))
        (message "This line has no committed revision")
      (let ((details
             (with-temp-buffer
               (let ((default-directory directory))
                 (when (eq 0 (process-file "git" nil t nil "show" "-s"
                                            "--format=%H%n%an%n%aI%n%n%B" hash))
                   (buffer-string))))))
        (if (not details)
            (message "Unable to read commit %s" hash)
          (with-current-buffer (get-buffer-create "*Git Blame Details*")
            (let ((inhibit-read-only t))
              (erase-buffer)
              (special-mode)
              (setq default-directory directory)
              (insert details "\n")
              (insert-text-button "Open commit in Magit"
                                  'action (lambda (_)
                                            (my/blame-show-magit info))
                                  'follow-link t)
              (insert "\n")
              (goto-address-mode 1)
              (goto-char (point-min))))
          (display-buffer "*Git Blame Details*"
                          '((display-buffer-reuse-window
                             display-buffer-pop-up-window)
                            (inhibit-same-window . t))))))))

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
