;;; init-dired.el --- dired configuration -*- lexical-binding: t; -*-

(use-package dired
  :ensure nil
  :hook (dired-mode . dired-hide-details-mode)
  :custom
  (dired-listing-switches "-alh --group-directories-first")
  (dired-recursive-copies 'always)
  (dired-recursive-deletes 'top)
  (dired-kill-when-opening-new-dired-buffer t)
  (dired-dwim-target t)
  (delete-by-moving-to-trash t))

(use-package dired-x
  :ensure nil
  :after dired)

(use-package nerd-icons-dired
  :ensure t
  :hook (dired-mode . nerd-icons-dired-mode))

(use-package dired-subtree
  :ensure t
  :after dired
  :bind (:map dired-mode-map
              ("TAB" . dired-subtree-toggle))
  :config
  (defun my/dired-subtree-refresh-icons ()
    "Refresh icons after inserting a subtree when icon mode is active."
    (when (bound-and-true-p nerd-icons-dired-mode)
      (nerd-icons-dired--refresh)))
  (add-hook 'dired-subtree-after-insert-hook
            #'my/dired-subtree-refresh-icons t))

(use-package dired-sidebar
  :ensure t
  :commands (dired-sidebar-toggle-sidebar)
  :custom
  (dired-sidebar-theme 'none))

;; Show an explicit Git status before file icons in Dired.
(defface my/dired-git-modified-face
  '((t (:inherit warning :weight bold)))
  "Face for modified files in Dired.")

(defface my/dired-git-added-face
  '((t (:inherit success :weight bold)))
  "Face for added files in Dired.")

(defface my/dired-git-deleted-face
  '((t (:inherit error :weight bold)))
  "Face for deleted files in Dired.")

(defface my/dired-git-untracked-face
  '((t (:inherit font-lock-constant-face :weight bold)))
  "Face for untracked files in Dired.")

(defvar-local my/dired-git-status-overlays nil)

(defun my/dired-git-status-face (status)
  "Return a face suitable for Git porcelain STATUS."
  (cond
   ((string= status "??") 'my/dired-git-untracked-face)
   ((string-match-p "[U]" status) 'my/dired-git-deleted-face)
   ((string-match-p "[D]" status) 'my/dired-git-deleted-face)
   ((string-match-p "[A]" status) 'my/dired-git-added-face)
   (t 'my/dired-git-modified-face)))

(defun my/dired-git-status-label (status)
  "Return a compact display label for Git porcelain STATUS."
  (let ((label (if (string= status "??")
                   "?"
                 (string-trim status))))
    (format "%-2s" label)))

(defun my/dired-git-status-entries ()
  "Return Git porcelain status entries for the current Dired directory."
  (when (and (executable-find "git")
             (locate-dominating-file default-directory ".git"))
    (with-temp-buffer
      (let ((default-directory default-directory)
            (coding-system-for-read 'utf-8-unix))
        (when (zerop
               (process-file
                "git" nil t nil
                "-c" "core.quotepath=false"
                "status" "--porcelain=v1" "-z" "--untracked-files=all" "--" "."))
          (let ((records (split-string (buffer-string) "\0" t))
                entries)
            (while records
              (let ((record (pop records)))
                (when (>= (length record) 4)
                  (let ((status (substring record 0 2))
                        (path (substring record 3)))
                    (push (cons status path) entries)
                    ;; With -z, rename/copy records carry the old path as the
                    ;; following NUL-separated field.  The first path is the
                    ;; destination, which is the one Dired should annotate.
                    (when (and records
                               (or (memq (aref status 0) '(?R ?C))
                                   (memq (aref status 1) '(?R ?C))))
                      (pop records))))))
            (nreverse entries)))))))

(defun my/dired-show-git-status ()
  "Show a fixed-width Git status column before file icons in Dired."
  (mapc #'delete-overlay my/dired-git-status-overlays)
  (setq my/dired-git-status-overlays nil)
  (when (derived-mode-p 'dired-mode)
    (let ((directory (or (locate-dominating-file default-directory ".git")
                         default-directory))
          (statuses (make-hash-table :test #'equal)))
      (dolist (entry (my/dired-git-status-entries))
        (pcase-let ((`(,status . ,path) entry))
          (puthash (expand-file-name path directory) status statuses)))
      (save-excursion
        (goto-char (point-min))
        (while (not (eobp))
          (when-let* ((file (dired-get-filename nil t)))
            (dired-move-to-filename)
            (let* ((status (gethash (expand-file-name file) statuses))
                   (label (if status
                              (my/dired-git-status-label status)
                            "  "))
                   (pos (if (bound-and-true-p nerd-icons-dired-mode)
                            (max (point-min) (1- (point)))
                          (point)))
                   (overlay (make-overlay pos pos)))
              (overlay-put
               overlay 'before-string
               (if status
                   (propertize label 'face (my/dired-git-status-face status))
                 label))
              (push overlay my/dired-git-status-overlays)))
          (forward-line 1))))))

;; Run after other Dired decoration hooks and refresh after local saves.
(add-hook 'dired-after-readin-hook #'my/dired-show-git-status t)
(add-hook 'dired-mode-hook #'my/dired-show-git-status t)

(defun my/dired-sidebar-refresh-git-status ()
  "Refresh Git status overlays after changing a sidebar subtree."
  (when (derived-mode-p 'dired-sidebar-mode)
    (my/dired-show-git-status)))

;; Rebuild Git overlays after subtree changes, following icon refresh.
(with-eval-after-load 'dired-subtree
  (add-hook 'dired-subtree-after-insert-hook
            #'my/dired-sidebar-refresh-git-status t)
  (add-hook 'dired-subtree-after-remove-hook
            #'my/dired-sidebar-refresh-git-status t))

(defun my/dired-refresh-git-status-after-save ()
  "Refresh Git markers in local Dired buffers for the saved file's repository."
  (when (and buffer-file-name (not (file-remote-p buffer-file-name)))
    (let ((root (locate-dominating-file buffer-file-name ".git")))
      (when root
        (dolist (buffer (buffer-list))
          (with-current-buffer buffer
            (when (and (derived-mode-p 'dired-mode)
                       (not (file-remote-p default-directory))
                       (equal root (locate-dominating-file default-directory ".git")))
              (my/dired-show-git-status))))))))

(add-hook 'after-save-hook #'my/dired-refresh-git-status-after-save)

(provide 'init-dired)
;;; init-dired.el ends here
