;;; init-eshell.el --- Eshell configuration -*- lexical-binding: t; -*-

(require 'eshell)
(require 'em-hist)
(require 'em-prompt)
(require 'project)
(require 'seq)
(require 'subr-x)
(require 'transient)

(setq eshell-history-size 10000
      eshell-hist-ignoredups t
      eshell-history-append t
      eshell-save-history-on-exit t)

(defun my/eshell-color-status ()
  "Highlight only the nonzero status in the standard prompt."
  (when (and eshell-highlight-prompt
             (not (eshell-exit-success-p)))
    (save-excursion
      (let ((inhibit-read-only t)
            (end (point)))
        (when (re-search-backward
               " \\(\\[[0-9]+\\]\\) [#$] $"
               (line-beginning-position) t)
          (when (and (= (match-end 0) end)
                     (eq (get-text-property (match-beginning 1) 'field)
                         'prompt))
            (put-text-property (match-beginning 1) (match-end 1)
                               'font-lock-face '(error eshell-prompt))))))))

(add-hook 'eshell-after-prompt-hook #'my/eshell-color-status)

(defun my/eshell-session-name (root name)
  "Return an unambiguous Eshell buffer name for ROOT and NAME."
  (format "*eshell:%s:%s*"
          (abbreviate-file-name (directory-file-name (expand-file-name root)))
          name))

(defun my/project-eshell-session (name)
  "Open or reuse named Eshell session NAME for the current project."
  (interactive "sSession name: ")
  (when (string-empty-p (string-trim name))
    (user-error "Session name must not be empty"))
  (let* ((default-directory (project-root (project-current t)))
         (eshell-buffer-name (my/eshell-session-name default-directory name))
         (existing (get-buffer eshell-buffer-name)))
    (when (and existing
               (not (with-current-buffer existing (derived-mode-p 'eshell-mode))))
      (user-error "Buffer name already in use"))
    (eshell)))

(defun my/eshell-switch-session ()
  "Select an existing Eshell session."
  (interactive)
  (let ((buffers (seq-filter
                  (lambda (buffer)
                    (with-current-buffer buffer (derived-mode-p 'eshell-mode)))
                  (buffer-list))))
    (unless buffers (user-error "No Eshell sessions"))
    (switch-to-buffer
     (completing-read "Eshell: " (mapcar #'buffer-name buffers) nil t))))

(defun my/eshell-new-session ()
  "Create an additional Eshell session."
  (interactive)
  (eshell t))

(defun eshell/root ()
  "Change to the current project root."
  (if-let* ((project (project-current)))
      (eshell/cd (project-root project))
    (user-error "Not inside a project")))

(defun eshell/project-info ()
  "Print information about the current project."
  (if-let* ((project (project-current)))
      (progn
        (eshell-printn (format "Project: %s" (project-name project)))
        (eshell-printn (format "Root: %s" (project-root project)))
        (eshell-printn (format "Directory: %s" default-directory)))
    (user-error "Not inside a project")))

(defun eshell/dev-info ()
  "Print development tool paths."
  (eshell-printn (format "Emacs: %s" emacs-version))
  (eshell-printn (format "Directory: %s" default-directory))
  (dolist (tool '("git" "dotnet" "docker" "mise"))
    (eshell-printn (format "%-8s %s" tool
                           (or (executable-find tool) "NOT FOUND")))))

(defun eshell/open-files ()
  "Print visited files."
  (dolist (buffer (buffer-list))
    (when-let* ((file (buffer-file-name buffer)))
      (eshell-printn file))))

(defun eshell/modified-files ()
  "Print unsaved visited files."
  (dolist (buffer (buffer-list))
    (when (and (buffer-file-name buffer) (buffer-modified-p buffer))
      (eshell-printn (buffer-file-name buffer)))))

(defun eshell/emacs-processes ()
  "Print Emacs process information."
  (dolist (proc (process-list))
    (eshell-printn (format "%-30s %-12s %s"
                           (process-name proc) (process-status proc)
                           (or (process-id proc) "-")))))

(defun eshell/branch ()
  "Return the current Git branch."
  (car (process-lines "git" "branch" "--show-current")))

(defun eshell/magit ()
  "Open Magit for the current directory."
  (magit-status default-directory)
  t)

(defun eshell/dir (&optional directory)
  "Open DIRECTORY in Dired."
  (dired (or directory default-directory))
  t)

(defun eshell/edit (file)
  "Visit FILE."
  (find-file file)
  t)

(defun eshell/project-doctor ()
  "Print project information, tool paths, Git status and unsaved project files."
  (let* ((project (or (project-current) (user-error "Not inside a project")))
         (root (project-root project))
         (default-directory root))
    (eshell/project-info)
    (eshell-printn "\n=== Tools ===")
    (eshell/dev-info)
    (eshell-printn "\n=== Git status ===")
    (dolist (line (process-lines "git" "status" "--short"))
      (eshell-printn line))
    (eshell-printn "\n=== Unsaved project files ===")
    (dolist (buffer (buffer-list))
      (let ((file (buffer-file-name buffer)))
        (when (and file (buffer-modified-p buffer)
                   (file-in-directory-p file root))
          (eshell-printn file))))))

(transient-define-prefix my/eshell-menu ()
  "Manage Eshell sessions."
  [["Sessions"
    ("e" "Project Eshell" project-eshell)
    ("n" "Named session" my/project-eshell-session)
    ("s" "Switch session" my/eshell-switch-session)
    ("a" "New Eshell" my/eshell-new-session)]
   ["Tools"
    ("d" "Dired" dired)
    ("t" "Eat" eat)]])

(global-set-key (kbd "C-c E") #'my/eshell-menu)

(provide 'init-eshell)
;;; init-eshell.el ends here
