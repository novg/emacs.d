;;; init-agent-notifications.el --- Agent Shell desktop notifications -*- lexical-binding: t; -*-

(require 'notifications)
(require 'subr-x)

(defgroup my/agent-notifications nil
  "Desktop notifications for Agent Shell."
  :group 'applications)

(defcustom my/agent-notifications-enabled t
  "Whether Agent Shell sends desktop notifications."
  :type 'boolean
  :group 'my/agent-notifications)

(defvar-local my/agent-notifications-subscription nil)
(defvar-local my/agent-notifications-cancelled nil)
(defvar-local my/agent-notifications-failed nil)

(defun my/agent-notifications-visible-p (buffer)
  "Return non-nil when BUFFER is visible in a focused frame."
  (seq-some (lambda (window)
              (eq (frame-focus-state (window-frame window)) t))
            (get-buffer-window-list buffer nil t)))

(defun my/agent-notifications-open (buffer _id action)
  "Open BUFFER when notification ACTION is selected."
  (when (and (member action '("default" "open"))
             (buffer-live-p buffer))
    (let ((window (get-buffer-window buffer t)))
      (if window
          (progn
            (select-frame-set-input-focus (window-frame window))
            (select-window window))
        (pop-to-buffer buffer)
        (select-frame-set-input-focus (selected-frame))))))

(defun my/agent-notifications-send (buffer body urgency timeout)
  "Notify about BUFFER with BODY, URGENCY and TIMEOUT."
  (when (and my/agent-notifications-enabled
             (buffer-live-p buffer)
             (not (my/agent-notifications-visible-p buffer)))
    (condition-case err
        (notifications-notify
         :title (format "Agent Shell — %s" (buffer-name buffer))
         :body body
         :app-name "Emacs"
         :desktop-entry "emacs"
         :app-icon "emacs"
         :transient nil
         :urgency urgency
         :timeout timeout
         :actions '("default" "Open session" "open" "Open session")
         :on-action (apply-partially #'my/agent-notifications-open buffer))
      (error (message "Agent Shell notification: %s"
                      (error-message-string err))))))

(defun my/agent-notifications-event (buffer event)
  "Handle Agent Shell EVENT for BUFFER."
  (when (buffer-live-p buffer)
    (with-current-buffer buffer
      (let ((data (alist-get :data event)))
        (pcase (alist-get :event event)
          ('input-submitted
           (setq my/agent-notifications-cancelled nil
                 my/agent-notifications-failed nil))
          ('permission-response
           (when (alist-get :cancelled data)
             (setq my/agent-notifications-cancelled t)))
          ('permission-request
           (my/agent-notifications-send buffer "Агент ожидает разрешения"
                                        'critical 0))
          ('error
           (unless (or my/agent-notifications-cancelled
                       my/agent-notifications-failed)
             (setq my/agent-notifications-failed t)
             (my/agent-notifications-send buffer "Ошибка агента"
                                          'critical 0)))
          ('turn-complete
           (unless (or my/agent-notifications-cancelled
                       my/agent-notifications-failed
                       (member (alist-get :stop-reason data)
                               '(cancelled canceled "cancelled" "canceled")))
             (my/agent-notifications-send buffer "Агент завершил работу"
                                          'normal 5000))
           (setq my/agent-notifications-cancelled nil
                 my/agent-notifications-failed nil))
          ('clean-up
           (setq my/agent-notifications-subscription nil)))))))

(defun my/agent-notifications-subscribe ()
  "Subscribe once to events in the current Agent Shell buffer."
  (unless my/agent-notifications-subscription
    (when (fboundp 'agent-shell-subscribe-to)
      (setq my/agent-notifications-subscription
            (agent-shell-subscribe-to
             :shell-buffer (current-buffer)
             :on-event (apply-partially #'my/agent-notifications-event
                                        (current-buffer)))))))

(add-hook 'agent-shell-mode-hook #'my/agent-notifications-subscribe)

(provide 'init-agent-notifications)
;;; init-agent-notifications.el ends here
