;;; init-blame.el --- Current-line Git blame -*- lexical-binding: t; -*-

(require 'rx)

(defun my/blame-committed-p (hash)
  "Return non-nil for a real Git commit HASH."
  (and (stringp hash)
       (string-match-p (rx string-start (repeat 7 64 hex-digit) string-end) hash)
       (not (string-match-p (rx string-start (+ "0") string-end) hash))))

(defun my/blame-tooltip (info)
  "Show aligned commit metadata using standard theme faces."
  (let ((hash (plist-get info :commit-hash))
        (author (or (plist-get info :raw-commit-author)
                    (plist-get info :commit-author) ""))
        (date (or (plist-get info :commit-date) ""))
        (time (or (plist-get info :commit-time) ""))
        (subject (or (plist-get info :commit-message) "")))
    (if (my/blame-committed-p hash)
        (concat
         (propertize "hash:    " 'face 'font-lock-keyword-face) hash "\n"
         (propertize "author:  " 'face 'font-lock-keyword-face) author "\n"
         (propertize "date:    " 'face 'font-lock-keyword-face) date " " time
         "\n\n"
         (propertize subject 'face '(font-lock-string-face italic))
         "\n\n"
         (propertize "Mouse-1 / C-c g m — Open in Magit" 'face 'shadow))
      "Not committed yet")))

(defun my/blame-fit-annotation (original text)
  "Fit annotation TEXT to available pixels, retaining its properties."
  (let ((window (get-buffer-window (current-buffer) t)))
    (if (not (and (window-live-p window)
                  (display-graphic-p (window-frame window))))
        (funcall original text)
      (with-selected-window window
        (save-excursion
          (end-of-line)
          (let* ((used (car (window-text-pixel-size
                            window (line-beginning-position) (point))))
                 (cell (max 1 (frame-char-width (window-frame window))))
                 (available (- (window-body-width window t) used (* 2 cell))))
            (cond
             ((< available (* 8 cell)) "")
             ((<= (string-pixel-width text) available) text)
             (t
              (let ((lo 0) (hi (length text)))
                (while (< lo hi)
                  (let ((mid (/ (+ lo hi 1) 2)))
                    (if (<= (string-pixel-width
                             (concat (substring text 0 mid) "…"))
                            available)
                        (setq lo mid)
                      (setq hi (1- mid)))))
                (if (or (= lo 0)
                        (string-match-p "\\\`[[:space:]]*\\'" (substring text 0 lo)))
                    ""
                  (concat (substring text 0 lo)
                          (apply #'propertize "…"
                                 (text-properties-at (1- lo) text)))))))))))))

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
  (blamer-max-commit-message-length 1000)
  (blamer-force-truncate-long-line t)
  (blamer-smart-background-p nil)
  (blamer-tooltip-function #'my/blame-tooltip)
  (blamer-show-avatar-p nil)
  (blamer-bindings '(("<mouse-1>" . my/blame-show-magit)
                     ("<mouse-3>" . my/blame-show-magit)))
  :custom-face
  (blamer-face ((t :inherit shadow :background unspecified :slant italic)))
  :config
  (advice-add 'blamer--maybe-normalize-truncated-line
              :around #'my/blame-fit-annotation)
  (global-blamer-mode 1))

(provide 'init-blame)
;;; init-blame.el ends here
