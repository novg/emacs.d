;;; init-blame.el --- Current-line Git blame -*- lexical-binding: t; -*-

(require 'rx)

(defun my/blame-committed-p (hash)
  "Return non-nil for a real Git commit HASH."
  (and (stringp hash)
       (string-match-p (rx string-start (repeat 7 64 hex-digit) string-end) hash)
       (not (string-match-p (rx string-start (+ "0") string-end) hash))))

(defun my/blame-tooltip-field (label value)
  "Format a left-aligned LABEL and VALUE for the blame tooltip."
  (concat (propertize (format "%-8s" label) 'face 'font-lock-keyword-face)
          value))

(defun my/blame-tooltip-box (text)
  "Surround TEXT with a theme-aware text border and padding.
Preserve existing faces and measure display columns, not characters."
  (let* ((lines (split-string text "\n" nil))
         (width (apply #'max 0 (mapcar #'string-width lines)))
         (padding 2)
         (edge (lambda (s) (propertize s 'face 'shadow)))
         (horizontal (make-string (+ width (* 2 padding)) ?─))
         (empty (make-string (+ width (* 2 padding)) 32)))
    (mapconcat
     #'identity
     (append
      (list (funcall edge (concat "┌" horizontal "┐"))
            (concat (funcall edge "│") empty (funcall edge "│")))
      (mapcar (lambda (line)
                (concat (funcall edge "│")
                        (make-string padding 32)
                        line
                        (make-string (+ padding (- width (string-width line))) 32)
                        (funcall edge "│")))
              lines)
      (list (concat (funcall edge "│") empty (funcall edge "│"))
            (funcall edge (concat "└" horizontal "┘"))))
     "\n")))

(defun my/blame-tooltip-content (info)
  "Format an aligned, theme-aware commit tooltip."
  (let ((author (or (plist-get info :raw-commit-author)
                    (plist-get info :commit-author) ""))
        (date (or (plist-get info :commit-date) ""))
        (time (or (plist-get info :commit-time) ""))
        (hash (or (plist-get info :commit-hash) ""))
        (subject (or (plist-get info :commit-message) "")))
    (if (my/blame-committed-p hash)
        (concat
         (my/blame-tooltip-field "hash:" hash)
         "\n"
         (my/blame-tooltip-field "author:" author)
         "\n"
         (my/blame-tooltip-field "date:" (format "%s %s" date time))
         "\n\n"
         (propertize subject 'face '(font-lock-string-face italic))
         "\n\n"
         (propertize "Mouse-1 / C-c g m — Open in Magit" 'face 'shadow))
      (concat (my/blame-tooltip-field "author:" author)
              "\n" (if (string= subject "") "Not committed yet" subject)))))

(defun my/blame-tooltip (info)
  "Show the formatted blame tooltip with a text border."
  (my/blame-tooltip-box (my/blame-tooltip-content info)))

(defun my/blame-show-magit (info)
  "Open the blamed commit INFO in Magit."
  (let ((hash (plist-get info :commit-hash)))
    (if (my/blame-committed-p hash)
        (progn (require 'magit) (magit-show-commit hash))
      (message "This line has no committed revision"))))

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

(defun my/blame-line-magit ()
  "Show the current line's commit in Magit."
  (interactive)
  (my/blame-show-magit (my/blame-current-line-info)))

(defvar my/blame-command-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "b") #'blamer-mode)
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
  (blamer-bindings '(("<mouse-1>" . my/blame-show-magit)
                     ("<mouse-3>" . my/blame-show-magit)))
  :custom-face
  (blamer-face ((t :inherit shadow :background unspecified :slant italic)))
  :config
  (global-blamer-mode 1))

(provide 'init-blame)
;;; init-blame.el ends here
