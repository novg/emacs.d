;;; init-tasks.el --- local Tracker task commands -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'transient)
(require 'dired)

(defcustom my/task-fetch-script
  (expand-file-name "~/.agents/skills/get-current-task/scripts/fetch-task.py")
  "Path to the standalone task downloader."
  :type 'file :group 'tools)

(defun my/task--root ()
  (when (file-remote-p default-directory)
    (user-error "Task commands require a local Git repository"))
  (or (locate-dominating-file default-directory ".git")
      (user-error "Not in a Git repository")))

(defun my/task--current-key (root)
  (let ((default-directory root)
        (case-fold-search nil))
    (with-temp-buffer
      (unless (eq 0 (process-file "git" nil t nil "branch" "--show-current"))
        (user-error "Cannot read Git branch"))
      (goto-char (point-min))
      (let (keys)
        (while (re-search-forward "[A-Z]+-[0-9]+" nil t)
          (cl-pushnew (match-string-no-properties 0) keys :test #'equal))
        (unless (= (length keys) 1)
          (user-error "No unique task key in branch; use f to specify a key"))
        (car keys)))))

(defun my/task--read-key ()
  (let ((key (read-string "Tracker key: "))
        (case-fold-search nil))
    (unless (string-match-p "\\`[A-Z]+-[0-9]+\\'" key)
      (user-error "Invalid Tracker key"))
    key))

(defun my/task--directory ()
  (let* ((root (my/task--root))
         (key (my/task--current-key root))
         (dir (expand-file-name (concat ".workflows/tasks/current/" key "/") root)))
    (unless (file-directory-p dir)
      (user-error "Task not downloaded; use g first"))
    dir))

(defun my/task--run (key &rest flags)
  (let* ((root (my/task--root))
         (python (or (executable-find "python3") (user-error "python3 not found")))
         (buffer (get-buffer-create (format "*Tracker %s · %s*" key
                                             (directory-file-name root)))))
    (unless (file-readable-p my/task-fetch-script)
      (user-error "Task downloader not found: %s" my/task-fetch-script))
    (when (process-live-p (get-buffer-process buffer))
      (user-error "Download already running in this buffer"))
    (with-current-buffer buffer
      (special-mode)
      (setq default-directory root)
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (format "Tracker %s\nRepository: %s\n\n" key root))))
    (let ((default-directory root))
      (make-process
       :name (concat "tracker-" key)
       :buffer buffer
       :command (append (list python my/task-fetch-script key) flags)
       :connection-type 'pipe
       :coding 'utf-8-unix
       :noquery nil
       :filter (lambda (process output)
                 (when (buffer-live-p (process-buffer process))
                   (with-current-buffer (process-buffer process)
                     (let ((inhibit-read-only t))
                       (save-excursion (goto-char (point-max)) (insert output))))))
       :sentinel (lambda (process _event)
                   (when (memq (process-status process) '(exit signal))
                     (let ((status (process-exit-status process)))
                       (when (buffer-live-p (process-buffer process))
                         (with-current-buffer (process-buffer process)
                           (let ((inhibit-read-only t))
                             (save-excursion
                               (goto-char (point-max))
                               (insert (format "\nExit: %s\n" status))))))
                       (message "Tracker %s: %s" key
                                (if (zerop status) "OK" "failed or partial; inspect output")))))))
    (pop-to-buffer buffer)))

(defun my/task-fetch ()
  (interactive)
  (my/task--run (my/task--current-key (my/task--root))))

(defun my/task-refresh ()
  (interactive)
  (my/task--run (my/task--current-key (my/task--root)) "--refresh"))

(defun my/task-fetch-key (key)
  (interactive (list (my/task--read-key)))
  (my/task--run key))

(defun my/task-browse ()
  (interactive)
  (dired (my/task--directory)))

(defun my/task-open-issue ()
  (interactive)
  (let* ((dir (my/task--directory))
         (key (file-name-nondirectory (directory-file-name dir)))
         (tracker (expand-file-name "tracker/" dir))
         (pattern (concat "\\`\\(?:" (regexp-quote key) "\\|\\["
                          (regexp-quote key) "\\]\\)_.*\\.md\\'"))
         (case-fold-search nil)
         (files (and (file-directory-p tracker)
                     (directory-files tracker t pattern))))
    (unless (= (length files) 1)
      (user-error "Expected one Tracker Markdown file; use d to inspect"))
    (find-file (car files))))

(defun my/task-open-wiki ()
  (interactive)
  (let* ((wiki (expand-file-name "wiki/" (my/task--directory)))
         (files (and (file-directory-p wiki)
                     (directory-files wiki nil "\\.md\\'"))))
    (unless files (user-error "No downloaded Wiki pages"))
    (find-file (expand-file-name (completing-read "Wiki page: " files nil t) wiki))))

(transient-define-prefix my/task-menu ()
  "Download and browse local Tracker materials without an AI agent."
  [["Download"
    ("g" "Get current task" my/task-fetch)
    ("r" "Refresh current task" my/task-refresh)
    ("f" "Fetch by key" my/task-fetch-key)]
   ["Browse current task"
    ("d" "Task directory" my/task-browse)
    ("t" "Tracker description" my/task-open-issue)
    ("w" "Wiki page" my/task-open-wiki)]])

(unless (lookup-key global-map (kbd "C-c T"))
  (global-set-key (kbd "C-c T") #'my/task-menu))

(provide 'init-tasks)
;;; init-tasks.el ends here
