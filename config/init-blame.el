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
              (use-local-map (copy-keymap (current-local-map)))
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
              (goto-char (point-min))
              (while (re-search-forward goto-address-url-regexp nil t)
                (let ((url (match-string-no-properties 0)))
                  (when (or (string-prefix-p "https://" url)
                            (string-prefix-p "http://" url))
                    (make-text-button
                     (match-beginning 0) (match-end 0)
                     'action (lambda (_) (browse-url url))
                     'follow-link t))))
              (local-set-key (kbd "<escape>") #'quit-window)
              (local-set-key (kbd "TAB") #'forward-button)
              (local-set-key (kbd "<backtab>") #'backward-button)
              (local-set-key (kbd "RET") #'push-button)
              (local-set-key (kbd "SPC") #'scroll-up-command)
              (local-set-key (kbd "S-SPC") #'scroll-down-command)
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

(defun my/blame-current-line-info ()
  "Read the current line's commit from Git, independently of Blamer's timer."
  (unless (and buffer-file-name (not (file-remote-p buffer-file-name)))
    (user-error "Open a local Git-tracked file first"))
  (when (buffer-modified-p)
    (user-error "Save the buffer before looking up blame"))
  (let* ((file buffer-file-name)
         (line (line-number-at-pos nil t))
         (directory (file-name-directory file))
         (range (format "%d,%d" line line))
         (hash
          (with-temp-buffer
            (let ((default-directory directory))
              (when (eq 0 (process-file "git" nil t nil "blame"
                                         "--line-porcelain" "-L" range
                                         "--" (file-name-nondirectory file)))
                (goto-char (point-min))
                (car (split-string (buffer-substring-no-properties
                                    (line-beginning-position)
                                    (line-end-position)))))))))
    (unless (my/blame-committed-p hash)
      (user-error "No committed revision for this line"))
    (list :commit-hash hash)))

(defun my/blame-line-details ()
  "Show details for the current line."
  (interactive)
  (my/blame-show-details (my/blame-current-line-info)))

(defun my/blame-line-magit ()
  "Show the current line's commit in Magit."
  (interactive)
  (my/blame-show-magit (my/blame-current-line-info)))

(defvar my/blame-command-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "b") #'blamer-mode)
    (define-key map (kbd "d") #'my/blame-line-details)
    (define-key map (kbd "m") #'my/blame-line-magit)
    map)
  "Keymap for current-line Git blame commands.")
(global-set-key (kbd "C-c g") my/blame-command-map)
(with-eval-after-load 'which-key
  (which-key-add-key-based-replacements "C-c g" "Git blame"))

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
