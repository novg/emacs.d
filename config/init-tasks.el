;;; init-tasks.el --- local Tracker task commands -*- lexical-binding: t; -*-

(require 'cl-lib)
(require 'seq)
(require 'transient)
(require 'dired)

(defcustom my/task-fetch-script
  (expand-file-name "~/.agents/skills/get-current-task/scripts/fetch-task.py")
  "Path to the standalone task downloader."
  :type 'file :group 'tools)

(defun my/task--root ()
  (when (file-remote-p default-directory)
    (user-error "Task commands require a local Git repository"))
  (with-temp-buffer
    (unless (eq 0 (process-file "git" nil '(t nil) nil "rev-parse" "--show-toplevel"))
      (user-error "Not in a Git repository"))
    (file-name-as-directory
     (file-truename (string-trim-right (buffer-string) "\n")))))

(defun my/task--workflows-root (repository-root)
  "Find the nearest storage as in ~/.agents/shared/workflows.py, without writing."
  (let* ((root (file-name-as-directory (file-truename repository-root)))
         (home (file-name-as-directory (file-truename "~/")))
         (limit (if (string-prefix-p home root) home root))
         (dir root))
    (unless (and (file-directory-p root) (file-directory-p home))
      (user-error "Cannot resolve repository or home directory"))
    (catch 'found
      (while t
        ;; A trailing slash would dereference a symlink before inspection.
        (let* ((path (expand-file-name ".workflows" dir))
               (attrs (file-attributes path 'integer)))
          (cond
           ((eq t (file-attribute-type attrs)) (throw 'found path))
           ((or attrs (not (file-accessible-directory-p dir)))
            (user-error "Invalid or inaccessible storage: %s" path))
           ((equal dir limit) (throw 'found (expand-file-name ".workflows" root)))
           (t (setq dir (file-name-directory (directory-file-name dir))))))))))

(defun my/task--child (dir name)
  "Return a direct child without following symbolic links."
  (let ((path (expand-file-name name dir)))
    (when (file-symlink-p path)
      (user-error "Invalid symbolic link: %s" path))
    path))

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

(defun my/task--storage-path (path)
  "Return canonical storage and relative components for local PATH."
  (let ((case-fold-search nil))
    (when (string-match "/\\.workflows\\(?:/\\|\\'\\)" path)
      (let* ((parent (substring path 0 (1+ (match-beginning 0))))
             (parts (split-string (substring path (match-end 0)) "/" t))
             (storage (my/task--child (file-truename parent) ".workflows")))
        (seq-reduce #'my/task--child parts storage)
        (cons storage parts)))))

(defun my/task--buffer-storage ()
  "Recognize documents and Dired directories even outside a Git tree."
  (let ((path (or buffer-file-name default-directory)))
    (unless (file-remote-p path)
      ;; Check explicit storage components before resolving directory aliases.
      (or (my/task--storage-path path)
          (my/task--storage-path (file-truename path))))))

(defun my/task--source-root ()
  "Require a source buffer before selecting a repository for downloads."
  (when (or (my/task--buffer-storage)
            (and (not (file-remote-p default-directory))
                 (my/task--storage-path (file-truename default-directory))))
    (user-error "Run downloads from a source project buffer"))
  (my/task--root))

(defun my/task--directory ()
  (let ((storage (my/task--buffer-storage))
        (case-fold-search nil))
    (if storage
        (pcase storage
          (`(,root "tasks" ,(and area (or "current" "archive")) ,key . ,_)
           (unless (string-match-p "\\`[A-Z]+-[0-9]+\\'" key)
             (user-error "Invalid task key in path"))
           (let ((dir (expand-file-name (concat "tasks/" area "/" key) root)))
             (unless (file-directory-p dir)
               (user-error "Missing task directory"))
             (file-name-as-directory dir)))
          (_ (user-error "Open a task document or directory")))
      (let* ((root (my/task--root))
             (key (my/task--current-key root))
             (dir (seq-reduce #'my/task--child (list "tasks" "current" key)
                              (my/task--workflows-root root))))
        (unless (file-directory-p dir)
          (user-error "Task not downloaded; use g first"))
        (file-name-as-directory dir)))))

(defun my/task--run (root key &rest flags)
  (let* ((python (or (executable-find "python3") (user-error "python3 not found")))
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
  (let ((root (my/task--source-root)))
    (my/task--run root (my/task--current-key root))))

(defun my/task-refresh ()
  (interactive)
  (let ((root (my/task--source-root)))
    (my/task--run root (my/task--current-key root) "--refresh")))

(defun my/task-fetch-key (&optional key)
  (interactive)
  (let ((root (my/task--source-root)))
    (my/task--run root (or key (my/task--read-key)))))

(defun my/task-browse ()
  (interactive)
  (dired (my/task--directory)))

(defun my/task-open-issue ()
  (interactive)
  (let* ((dir (my/task--directory))
         (key (file-name-nondirectory (directory-file-name dir)))
         (tracker (my/task--child dir "tracker"))
         (pattern (concat "\\`\\(?:" (regexp-quote key) "\\|\\["
                          (regexp-quote key) "\\]\\)_.*\\.md\\'"))
         (case-fold-search nil)
         (files (and (file-directory-p tracker)
                     (directory-files tracker nil pattern))))
    (unless (= (length files) 1)
      (user-error "Expected one Tracker Markdown file; use d to inspect"))
    (find-file (my/task--child tracker (car files)))))

(defun my/task-open-wiki ()
  (interactive)
  (let* ((wiki (my/task--child (my/task--directory) "wiki"))
         (files (and (file-directory-p wiki)
                     (directory-files wiki nil "\\.md\\'"))))
    (unless files (user-error "No downloaded Wiki pages"))
    (find-file (my/task--child wiki (completing-read "Wiki page: " files nil t)))))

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
