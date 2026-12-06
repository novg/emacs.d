;;; init-packages.el --- Package maintenance -*- lexical-binding: t; -*-

(require 'package)
(require 'package-vc)
(require 'transient)
(require 'subr-x)

(defgroup my/package-maintenance nil
  "Local package maintenance."
  :group 'package)

(defcustom my/package-backup-directory
  (expand-file-name "package-backups/" user-emacs-directory)
  "Directory for complete package snapshots."
  :type 'directory)

(defun my/package--root ()
  "Return the local package directory, without a trailing slash."
  (directory-file-name (expand-file-name package-user-dir)))

(defun my/package--log (event)
  "Append EVENT to the maintenance log."
  (make-directory my/package-backup-directory t)
  (write-region (format "%s %s\n" (format-time-string "%FT%T%z") event)
                nil (expand-file-name "history.log" my/package-backup-directory)
                'append 'silent))

(defun my/package--copy (source destination)
  "Copy SOURCE to new DESTINATION, preserving Git metadata and symlinks."
  (unless (and (executable-find "cp") (not (file-exists-p destination)))
    (error "Need cp and a nonexistent destination: %s" destination))
  (with-temp-buffer
    (unless (eq 0 (process-file "cp" nil t nil "-a" "--" source destination))
      (error "Package copy failed: %s" (buffer-string)))))

(defun my/package-backup ()
  "Snapshot the installed package tree before maintenance."
  (interactive)
  (let* ((source (my/package--root))
         (root (file-name-as-directory
                (expand-file-name my/package-backup-directory)))
         (name (format-time-string "%Y%m%d-%H%M%S"))
         (target (expand-file-name name root))
         (stage nil))
    (unless (and (file-directory-p source)
                 (not (file-symlink-p source))
                 (not (file-remote-p source))
                 (not (file-remote-p root)))
      (user-error "Expected an existing local non-symlink package directory"))
    (make-directory root t)
    (when (file-in-directory-p root source)
      (user-error "Backup directory must be outside package-user-dir"))
    (while (file-exists-p target)
      (setq target (expand-file-name
                    (concat name "-" (format "%06x" (random #x1000000))) root)))
    (unwind-protect
        (progn
          (setq stage (make-temp-file (expand-file-name ".partial-" root) t))
          (my/package--copy source (expand-file-name "packages" stage))
          (with-temp-file (expand-file-name "package-root" stage)
            (insert source "\n"))
          (rename-file stage target)
          (setq stage nil))
      (when stage (delete-directory stage t)))
    (my/package--log (concat "BACKUP " target))
    (message "Package backup: %s" target)
    target))

(defun my/package--choices ()
  "Return installed packages with versions and source type."
  (mapcar
   (lambda (entry)
     (let ((desc (cadr entry)))
       (cons (format "%s  %s  [%s]"
                     (car entry)
                     (package-version-join (package-desc-version desc))
                     (if (package-vc-p desc) "VC"
                       (or (package-desc-archive desc) "archive")))
             desc)))
   package-alist))

(defun my/package-upgrade ()
  "Select an installed package, snapshot it all, and request its upgrade."
  (interactive)
  (let* ((choices (my/package--choices))
         (desc (cdr (assoc (completing-read "Upgrade installed package: "
                                           choices nil t)
                           choices)))
         (name (and desc (package-desc-name desc)))
         (vc (and desc (package-vc-p desc))))
    (unless desc (user-error "No package selected"))
    (unless vc
      (package-refresh-contents)
      (let ((available (cadr (assq name package-archive-contents))))
        (unless (and available
                     (version-list-< (package-desc-version desc)
                                    (package-desc-version available)))
          (user-error "No newer archive version for %s" name))))
    (when (yes-or-no-p (format "Back up all packages and upgrade %s? " name))
      (let ((backup (my/package-backup)))
        (my/package--log (format "START %s [%s] backup=%s"
                                 name (if vc "VC" "archive") backup))
        (condition-case err
            (progn
              (package-upgrade name)
              (my/package--log
               (format "RETURN %s; verify result, VC may still be running" name))
              (message "Upgrade requested for %s; inspect Messages/VC, then restart" name))
          (error
           (my/package--log (format "ERROR %s %S" name err))
           (signal (car err) (cdr err))))))))

(defun my/package-list-backups ()
  "Open backup directory for inspection."
  (interactive)
  (make-directory my/package-backup-directory t)
  (dired my/package-backup-directory))

(defun my/package-history ()
  "Open maintenance history."
  (interactive)
  (make-directory my/package-backup-directory t)
  (find-file (expand-file-name "history.log" my/package-backup-directory)))

(defun my/package-restore-instructions ()
  "Copy a restore command; never restore while Emacs is running."
  (interactive)
  (let* ((root (file-name-as-directory my/package-backup-directory))
         (choices (when (file-directory-p root)
                    (seq-filter
                     (lambda (dir)
                       (and (file-directory-p (expand-file-name "packages" dir))
                            (file-readable-p (expand-file-name "package-root" dir))))
                     (directory-files root t "^[0-9]"))))
         (snapshot (and choices
                        (completing-read "Restore snapshot: " choices nil t)))
         (script (expand-file-name "scripts/restore-packages.sh"
                                   user-emacs-directory)))
    (unless snapshot (user-error "No completed snapshots"))
    (let ((command (mapconcat #'shell-quote-argument
                              (list "bash" script snapshot (my/package--root))
                              " ")))
      (kill-new command)
      (message "Command copied. Close ALL Emacs processes, then paste in terminal."))))

(defun my/package-check ()
  "Check configuration parentheses and activate packages in a fresh process.
This is a smoke check, not a full startup or integration test."
  (interactive)
  (let* ((exe (expand-file-name invocation-name invocation-directory))
         (form
          (prin1-to-string
           (list 'progn
                 '(require 'package)
                 (list 'setq 'package-user-dir (my/package--root))
                 '(package-initialize)
                 (list 'dolist
                       (list 'file
                             (list 'quote
                                   (cons (expand-file-name "init.el" user-emacs-directory)
                                         (directory-files
                                          (expand-file-name "config" user-emacs-directory)
                                          t "\\.el\\'"))))
                       '(with-temp-buffer
                          (insert-file-contents file)
                          (emacs-lisp-mode)
                          (check-parens)))
                 '(require 'agent-shell)
                 '(require 'agent-shell-manager)
                 '(require 'agent-shell-permission-transient)
                 '(message "PASS: syntax and agent package load smoke check"))))
         (buffer (get-buffer-create "*Package Check*")))
    (with-current-buffer buffer (let ((inhibit-read-only t)) (erase-buffer)))
    (let* ((inhibit-read-only t)
           (status (process-file exe nil buffer nil "-Q" "--batch" "--eval" form)))
      (with-current-buffer buffer
        (special-mode)
        (goto-char (point-min)))
      (my/package--log (format "CHECK exit=%s" status))
      (display-buffer buffer)
      (unless (eq status 0)
        (user-error "Package smoke check failed; see *Package Check*")))))

(transient-define-prefix my/package-menu ()
  "Maintain installed packages without replacing package.el."
  [["Packages"
    ("l" "List packages" list-packages)
    ("r" "Refresh archives" package-refresh-contents)
    ("u" "Upgrade selected (archive / VC)" my/package-upgrade)]
   ["Backup & restore"
    ("b" "Create backup" my/package-backup)
    ("B" "Browse backups" my/package-list-backups)
    ("R" "Copy offline restore command" my/package-restore-instructions)]
   ["Diagnostics"
    ("c" "Smoke check" my/package-check)
    ("h" "Maintenance history" my/package-history)]])

;; Avoid silently replacing a user's existing global shortcut.
(unless (lookup-key global-map (kbd "C-c U"))
  (global-set-key (kbd "C-c U") #'my/package-menu))

(provide 'init-packages)
;;; init-packages.el ends here
