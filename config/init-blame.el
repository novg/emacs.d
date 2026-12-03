;;; init-blame.el --- Current-line Git blame -*- lexical-binding: t; -*-

(require 'button)
(require 'goto-addr)
(require 'subr-x)

(defun my/blame-committed-p (hash)
  "Return non-nil for a real Git commit HASH."
  (and (stringp hash)
       (string-match-p (rx string-start (repeat 7 64 hex-digit) string-end) hash)
       (not (string-match-p (rx string-start (+ "0") string-end) hash))))

(defvar my/blame-popup-frame nil)
(defvar my/blame-hover-timer nil)
(defvar my/blame-popup-watch nil)
(defvar my/blame-popup-origin nil)
(defvar my/blame-popup-anchor nil)

(defun my/blame-popup-close ()
  "Close the interactive blame popup."
  (interactive)
  (when (timerp my/blame-hover-timer)
    (cancel-timer my/blame-hover-timer))
  (setq my/blame-hover-timer nil)
  (when (timerp my/blame-popup-watch)
    (cancel-timer my/blame-popup-watch))
  (setq my/blame-popup-watch nil)
  (when (frame-live-p my/blame-popup-frame)
    (delete-frame my/blame-popup-frame))
  (setq my/blame-popup-frame nil))

(defun my/blame-popup-check ()
  "Keep the popup open while the pointer or focus is inside it."
  (when (frame-live-p my/blame-popup-frame)
    (let* ((mouse (mouse-pixel-position))
           (frame (car mouse))
           (xy (cdr mouse))
           (x (car xy))
           (y (cdr xy)))
      (unless (or (eq frame my/blame-popup-frame)
                  (eq (selected-frame) my/blame-popup-frame)
                  ;; Some graphical backends report child-frame coordinates
                  ;; relative to the parent instead.
                  (and (eq frame my/blame-popup-origin)
                       (numberp x) (numberp y)
                       (let* ((pos (frame-position my/blame-popup-frame))
                              (left (car pos))
                              (top (cdr pos)))
                         (or (and my/blame-popup-anchor
                                  (<= (abs (- y (cdr my/blame-popup-anchor))) 24))
                             (and (<= left x (+ left (frame-pixel-width my/blame-popup-frame)))
                                  (<= top y (+ top (frame-pixel-height my/blame-popup-frame))))))))
        ;; Do not dismiss on ambiguous pointer reports.
        (when (and (numberp x) (numberp y))
          (my/blame-popup-close))))))

(defun my/blame-popup-open (info buffer parent anchor)
  "Show INFO in a child frame near the hovered annotation."
  (setq my/blame-hover-timer nil)
  (when (and (buffer-live-p buffer) (frame-live-p parent)
             (eq (car (mouse-pixel-position)) parent)
             (numberp (cadr (mouse-pixel-position)))
             (numberp (cddr (mouse-pixel-position)))
             (<= (abs (- (cddr (mouse-pixel-position)) (cdr anchor))) 20))
    (condition-case err
        (with-current-buffer buffer
          (when-let ((details (my/blame-details-buffer info)))
            (my/blame-popup-close)
            (setq my/blame-popup-origin parent
                  my/blame-popup-anchor anchor)
            (let* ((cw (frame-char-width parent))
                   (ch (frame-char-height parent))
                   (width (max 20 (min 90 (- (/ (frame-pixel-width parent) cw) 4))))
                   (height (max 4 (min 22 (- (/ (frame-pixel-height parent) ch) 4))))
                   (left (max 0 (min (car anchor)
                                     (- (frame-pixel-width parent) (* width cw) 18))))
                   (below (+ (cdr anchor) ch))
                   (top (max 0 (if (< (+ below (* height ch) 18)
                                      (frame-pixel-height parent))
                                   below
                                 (- (cdr anchor) (* height ch) 12)))))
              (setq my/blame-popup-frame
                    (make-frame
                     `((parent-frame . ,parent)
                       (minibuffer . nil) (undecorated . t)
                       (no-accept-focus . nil) (no-focus-on-map . t)
                       (tab-bar-lines . 0)
                       (visibility . nil) (skip-taskbar . t)
                       (internal-border-width . 8)
                       (left . ,left) (top . ,top)
                       (width . ,width) (height . ,height)
                       (menu-bar-lines . 0) (tool-bar-lines . 0)
                       (vertical-scroll-bars . right)
                       (horizontal-scroll-bars . nil))))
              (let ((window (frame-root-window my/blame-popup-frame)))
                (set-window-buffer window details)
                (set-window-scroll-bars window nil 'right nil nil)
                (set-window-start window 1)
                (set-window-point window (with-current-buffer details (point-min))))
              (make-frame-visible my/blame-popup-frame)
              (setq my/blame-popup-watch
                    (run-with-timer 0.6 0.2 #'my/blame-popup-check)))))
      (error (message "Git blame popup: %s" (error-message-string err))))))

(defun my/blame-tooltip (info)
  "Return a help-echo callback that schedules an interactive popup."
  (lambda (window _object _position)
    (when (and (window-live-p window)
               (display-graphic-p (window-frame window))
               (my/blame-committed-p (plist-get info :commit-hash))
               (not (frame-live-p my/blame-popup-frame))
               (not (timerp my/blame-hover-timer)))
      (let ((mouse (mouse-pixel-position)))
        (when (and (eq (car mouse) (window-frame window))
                   (numberp (cadr mouse)) (numberp (cddr mouse)))
          (setq my/blame-hover-timer
                (run-with-timer 0.35 nil #'my/blame-popup-open
                                info (window-buffer window)
                                (car mouse) (cdr mouse))))))
    nil))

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
              (setq-local mode-line-format nil
                          header-line-format nil
                          cursor-type nil
                          truncate-lines nil)
              (visual-line-mode 1)
              (insert details "\n")
              (insert-text-button "Open commit in Magit"
                                  'action (lambda (_)
                                            (my/blame-popup-close)
                                            (let ((default-directory directory))
                                              (my/blame-show-magit info)))
                                  'follow-link t)
              (insert "\n")
              (goto-address-mode 1)
              (font-lock-ensure)
              (local-set-key (kbd "<mouse-1>") #'my/blame-open-url-at-click)
              (local-set-key (kbd "<escape>") #'my/blame-popup-close)
              (goto-char (point-min)))
            (current-buffer)))))))

(defun my/blame-show-details (info)
  "Open commit details in a regular window as a fallback."
  (my/blame-popup-close)
  (if-let ((buffer (my/blame-details-buffer info)))
      (display-buffer buffer
                      '((display-buffer-reuse-window display-buffer-pop-up-window)
                        (inhibit-same-window . t)))
    (message "No committed revision available")))

;; Do not close from pre-command-hook: mouse commands can be dispatched
;; before the child frame becomes selected. Close on explicit Escape or
;; pointer departure instead.
(defun my/blame-popup-escape ()
  (interactive)
  (if (frame-live-p my/blame-popup-frame)
      (my/blame-popup-close)
    (keyboard-escape-quit)))

(defun my/blame-open-url-at-click (event)
  "Open the URL at mouse EVENT in the details buffer."
  (interactive "e")
  (mouse-set-point event)
  (if (button-at (point))
      (push-button (point))
    (goto-address-at-point))))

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
