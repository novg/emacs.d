;;; init-agent-notifications.el --- Agent Shell desktop notifications -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'json)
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

(defun my/agent-notifications-user-frame-p (frame)
  "Return non-nil for a live user FRAME."
  (and (frame-live-p frame)
       (not (frame-parent frame))
       (not (frame-parameter frame 'tooltip))
       (not (eq (frame-parameter frame 'minibuffer) 'only))
       (not (equal (terminal-name frame) "initial_terminal"))))

(defun my/agent-notifications-target-window (buffer)
  "Find an existing window to show BUFFER, preferring PGTK over TTY."
  (let* ((selected (selected-frame))
         (frames (seq-filter #'my/agent-notifications-user-frame-p
                             (cons selected (delq selected (frame-list)))))
         (pgtk (seq-filter (lambda (frame) (eq (window-system frame) 'pgtk)) frames))
         (gui (seq-filter #'display-graphic-p frames))
         (eligible (or pgtk gui frames)))
    (or (seq-find (lambda (window)
                    (and (memq (window-frame window) eligible)
                         (not (window-minibuffer-p window))))
                  (get-buffer-window-list buffer 0 t))
        (seq-some #'get-largest-window eligible))))

(cl-defstruct (my/agent-notifications--operation
               (:constructor my/agent-notifications--operation-create))
  buffer frame timer file marker title)

(defvar my/agent-notifications-operation nil
  "Latest notification request, including the deferred window selection.")

(defun my/agent-notifications-begin (buffer)
  (when my/agent-notifications-operation
    (my/agent-notifications-finish my/agent-notifications-operation))
  (setq my/agent-notifications-operation
        (my/agent-notifications--operation-create :buffer buffer))
  (with-current-buffer buffer
    (add-hook 'kill-buffer-hook #'my/agent-notifications-cancel-buffer nil t))
  my/agent-notifications-operation)

(defun my/agent-notifications-open (buffer _id action)
  "Cancel older requests immediately and defer window selection."
  (when (and (member action '("default" "open")) (buffer-live-p buffer))
    (let ((operation (my/agent-notifications-begin buffer)))
      (setf (my/agent-notifications--operation-timer operation)
            (run-at-time 0.1 nil #'my/agent-notifications-show-buffer operation)))))

(defun my/agent-notifications-show-buffer (operation)
  "Show the latest request in an existing user window."
  (when (eq operation my/agent-notifications-operation)
    (let ((buffer (my/agent-notifications--operation-buffer operation))
          activating)
      (unwind-protect
          (when (buffer-live-p buffer)
            (let ((window (my/agent-notifications-target-window buffer)))
              (cond
               ((not (window-live-p window))
                (message "Agent Shell: no user window available for the notification"))
               ((and (eq operation my/agent-notifications-operation) (buffer-live-p buffer))
                (setf (my/agent-notifications--operation-frame operation) (window-frame window))
                (unless (eq (window-buffer window) buffer)
                  (set-window-buffer window buffer))
                (when (and (my/agent-notifications-operation-current-p operation)
                           (window-live-p window) (eq (window-buffer window) buffer))
                  (select-window window)
                  (setq activating
                        (my/agent-notifications-activate-frame
                         (my/agent-notifications--operation-frame operation) operation)))))))
        (unless activating (my/agent-notifications-finish operation))))))

(defun my/agent-notifications-operation-current-p (operation)
  (and (eq operation my/agent-notifications-operation)
       (buffer-live-p (my/agent-notifications--operation-buffer operation))
       (frame-live-p (my/agent-notifications--operation-frame operation))))

(defun my/agent-notifications-frame-focused-p (frame)
  (and (frame-live-p frame)
       (eq (frame-visible-p frame) t)
       (eq (frame-focus-state frame) t)))

(defun my/agent-notifications-kwin-call (path interface method handler &rest args)
  "Call a KWin METHOD asynchronously with a bounded reply timeout."
  (apply #'dbus-call-method-asynchronously
         :session "org.kde.KWin" path interface method handler :timeout 1000 args))

(defun my/agent-notifications-unloaded (success)
  (unless success (message "Agent Shell: KWin unloadScript returned false")))

(defun my/agent-notifications-unload-error (event err)
  (when (eq (dbus-event-handler event) #'my/agent-notifications-unloaded)
    (message "Agent Shell: KWin unloadScript: %s" (error-message-string err))))

(add-hook 'dbus-event-error-functions #'my/agent-notifications-unload-error)

(defun my/agent-notifications-unload (name)
  (condition-case err
      (my/agent-notifications-kwin-call
       "/Scripting" "org.kde.kwin.Scripting" "unloadScript"
       #'my/agent-notifications-unloaded name)
    (error (message "Agent Shell: unloadScript %s: %s" name (error-message-string err)))))

(defun my/agent-notifications-finish (operation)
  "Revoke the marker and release resources only for their owner."
  (when (eq operation my/agent-notifications-operation)
    (setq my/agent-notifications-operation nil)
    (let ((frame (my/agent-notifications--operation-frame operation))
          (buffer (my/agent-notifications--operation-buffer operation))
          (timer (my/agent-notifications--operation-timer operation))
          (file (my/agent-notifications--operation-file operation))
          (marker (my/agent-notifications--operation-marker operation)))
      (when (timerp timer) (cancel-timer timer))
      (when (buffer-live-p buffer)
        (with-current-buffer buffer
          (remove-hook 'kill-buffer-hook #'my/agent-notifications-cancel-buffer t)))
      (unwind-protect
          (when (and marker (frame-live-p frame)
                     (equal marker (frame-parameter frame 'title)))
            (set-frame-parameter frame 'title (my/agent-notifications--operation-title operation))
            (redisplay t))
        (when file
          (my/agent-notifications-unload (file-name-base file))
          (condition-case err
              (delete-file file)
            (error (message "Agent Shell: delete %s: %s" file (error-message-string err)))))))))

(defun my/agent-notifications-cancel-buffer ()
  (when (and my/agent-notifications-operation
             (eq (current-buffer)
                 (my/agent-notifications--operation-buffer my/agent-notifications-operation)))
    (my/agent-notifications-finish my/agent-notifications-operation)))

(defun my/agent-notifications-clean-frame (frame)
  (when (and my/agent-notifications-operation
             (eq frame (my/agent-notifications--operation-frame my/agent-notifications-operation)))
    (my/agent-notifications-finish my/agent-notifications-operation)))

(add-hook 'delete-frame-functions #'my/agent-notifications-clean-frame)

(defun my/agent-notifications-kwin-script (marker)
  "Return a KWin script that activates only an unambiguous Emacs window."
  ;; Even a single window can receive an already queued run after cancellation.
  (format
   (concat "const matches = workspace.windowList().filter("
           "w => w.normalWindow && w.pid === %d && w.caption === %s);\n"
           "if (matches.length === 1) {\n"
           "  matches[0].minimized = false;\n"
           "  workspace.activeWindow = matches[0];\n"
           "}\n")
   (emacs-pid) (json-serialize marker)))

(defun my/agent-notifications-check-kwin (operation deadline)
  "Check actual frame focus and finish on success or at DEADLINE."
  (let ((frame (my/agent-notifications--operation-frame operation))
        (marker (my/agent-notifications--operation-marker operation)))
    (cond
     ((or (not (my/agent-notifications-operation-current-p operation))
          (my/agent-notifications-frame-focused-p frame)
          (and marker (not (equal marker (frame-parameter frame 'title)))))
      (my/agent-notifications-finish operation))
     ((>= (float-time) deadline)
      (my/agent-notifications-finish operation)
      (message "Agent Shell: KWin activation did not focus the target frame")))))

(defun my/agent-notifications-run-kwin (operation id)
  (let ((marker (my/agent-notifications--operation-marker operation))
        (frame (my/agent-notifications--operation-frame operation)))
    (cond
     ;; loadScript may have completed after the original unload request.
     ((not (eq operation my/agent-notifications-operation))
      (when (and (integerp id) (>= id 0))
        (my/agent-notifications-unload marker)))
     ((or (not (my/agent-notifications-operation-current-p operation))
          (not (equal marker (frame-parameter frame 'title)))
          (my/agent-notifications-frame-focused-p frame))
      (my/agent-notifications-finish operation))
     (t
      (condition-case err
          (if (and (integerp id) (>= id 0))
              (my/agent-notifications-kwin-call
               (format "/Scripting/Script%d" id) "org.kde.kwin.Script" "run" nil)
            (error "KWin did not load the activation script"))
        (error
         (my/agent-notifications-finish operation)
         (message "Agent Shell KWin activation: %s" (error-message-string err))))))))

(defun my/agent-notifications-start-kwin (operation)
  (let* ((frame (my/agent-notifications--operation-frame operation))
         (file (make-temp-file "emacs-agent-activation-" nil ".js"))
         (name (file-name-base file)))
    (setf (my/agent-notifications--operation-file operation) file
          (my/agent-notifications--operation-marker operation) name
          (my/agent-notifications--operation-title operation) (frame-parameter frame 'title))
    (with-temp-file file
      (insert (my/agent-notifications-kwin-script name)))
    (set-frame-parameter frame 'title name)
    (redisplay t)
    (when (my/agent-notifications-operation-current-p operation)
      (setf (my/agent-notifications--operation-timer operation)
            (run-at-time 0.1 0.1 #'my/agent-notifications-check-kwin
                         operation (+ (float-time) 2)))
      (my/agent-notifications-kwin-call
       "/Scripting" "org.kde.kwin.Scripting" "loadScript"
       (apply-partially #'my/agent-notifications-run-kwin operation) file name))))

(defun my/agent-notifications-after-native-focus (operation)
  (let ((frame (my/agent-notifications--operation-frame operation)))
    (if (not (my/agent-notifications-operation-current-p operation))
        (my/agent-notifications-finish operation)
      (condition-case err
          (if (and (not (my/agent-notifications-frame-focused-p frame))
                   (eq (window-system frame) 'pgtk)
                   (getenv "WAYLAND_DISPLAY"))
              (my/agent-notifications-start-kwin operation)
            (my/agent-notifications-finish operation))
        (error
         (my/agent-notifications-finish operation)
         (message "Agent Shell KWin activation: %s" (error-message-string err)))))))

(defun my/agent-notifications-activate-frame (frame &optional request)
  "Request native focus for FRAME, then try KWin if it does not get focus."
  (when (and (my/agent-notifications-user-frame-p frame)
             (display-graphic-p frame)
             (if request
                 (my/agent-notifications-operation-current-p request)
               (not (and my/agent-notifications-operation
                         (eq frame (my/agent-notifications--operation-frame
                                    my/agent-notifications-operation))))))
    (let ((operation (or request (my/agent-notifications-begin (current-buffer)))))
      (setf (my/agent-notifications--operation-frame operation) frame)
      (setf (my/agent-notifications--operation-timer operation)
            (run-at-time 0.2 nil #'my/agent-notifications-after-native-focus operation))
      (condition-case err
          (select-frame-set-input-focus frame)
        (error (message "Agent Shell focus request: %s" (error-message-string err))))
      t)))

(defun my/agent-notifications-test-activation ()
  "Test frame activation after five seconds, independently of notifications."
  (interactive)
  (run-at-time 5 nil #'my/agent-notifications-activate-frame
               (selected-frame))
  (message "Switch to another application within five seconds."))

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
         :actions '("default" "Open session")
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
