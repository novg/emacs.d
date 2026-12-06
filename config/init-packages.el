;;; init-packages.el --- Package maintenance -*- lexical-binding: t; -*-

(require 'package)
(require 'package-vc)
(require 'transient)
(require 'subr-x)
(require 'cl-lib)
(require 'seq)
(require 'lisp-mnt)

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

(defvar my/package--updates nil
  "Results of the last explicit update check.")
(defvar my/package--checked-at nil
  "Time of the last completed update check.")
(defvar my/package--busy nil
  "Non-nil while maintenance is running.")

(defcustom my/package-cache-file
  (expand-file-name "package-updates.el" "~/.cache/emacs/")
  "File holding update check data (never evaluated as Lisp code)."
  :type 'file)

(defcustom my/package-cache-max-age (* 24 60 60)
  "Maximum age of an update check in seconds."
  :type 'integer)

(defvar my/package--checked-time nil)

(defun my/package--cache-valid-p ()
  (and (numberp my/package--checked-time)
       (<= 0 (- (float-time) my/package--checked-time) my/package-cache-max-age)))

(defun my/package--cache-save ()
  "Atomically persist check results as data."
  (let* ((dir (file-name-directory my/package-cache-file))
         (tmp nil))
    (make-directory dir t)
    (unwind-protect
        (progn
          (setq tmp (make-temp-file (expand-file-name ".package-updates-" dir)))
          (with-temp-file tmp
            (let ((print-length nil) (print-level nil))
              (prin1 (list 1 (my/package--root) package-archives
                           my/package--checked-time my/package--updates)
                     (current-buffer))))
          (rename-file tmp my/package-cache-file t)
          (setq tmp nil))
      (when tmp (delete-file tmp)))))

(defun my/package--cache-clear ()
  (setq my/package--checked-time nil my/package--checked-at nil
        my/package--updates nil)
  (when (file-exists-p my/package-cache-file)
    (delete-file my/package-cache-file)))

(defun my/package--cache-load ()
  "Read and validate cached data without evaluating it."
  (when (file-readable-p my/package-cache-file)
    (condition-case err
        (with-temp-buffer
          (insert-file-contents my/package-cache-file)
          (let* ((read-circle nil)
                 (data (read (current-buffer)))
                 (stamp (nth 3 data))
                 (rows (nth 4 data)))
            (when (and (proper-list-p data) (= (length data) 5)
                       (eq (car data) 1)
                       (equal (nth 1 data) (my/package--root))
                       (equal (nth 2 data) package-archives)
                       (numberp stamp)
                       (<= 0 (- (float-time) stamp) my/package-cache-max-age)
                       (proper-list-p rows)
                       (cl-every
                        (lambda (row)
                          (and (proper-list-p row) (= (length row) 5)
                               (symbolp (car row))
                               (memq (nth 1 row) '(update current unknown))
                               (cl-every (lambda (v) (or (null v) (stringp v)))
                                         (nthcdr 2 row))
                               (or (not (eq (nth 1 row) 'update))
                                   (and (stringp (nth 2 row)) (stringp (nth 3 row))))))
                        rows))
              (setq my/package--checked-time stamp
                    my/package--checked-at (format-time-string "%F %T" (seconds-to-time stamp))
                    my/package--updates rows))))
      (error (message "Package cache ignored: %s" (error-message-string err))))))

(defun my/package--local-revision (desc)
  (if (package-vc-p desc)
      (my/package--git desc "rev-parse" "HEAD")
    (package-version-join (package-desc-version desc))))

(defun my/package--reconcile ()
  "Keep unchanged pending rows; account for dependencies upgraded indirectly."
  (setq my/package--updates
        (mapcar
         (lambda (row)
           (if (not (eq (nth 1 row) 'update)) row
             (let* ((name (car row))
                    (desc (cadr (assq name package-alist)))
                    (actual (and desc (condition-case nil
                                          (my/package--local-revision desc)
                                        (error nil))))
                    (candidate (and desc (not (package-vc-p desc))
                                    (cadr (assq name package-archive-contents)))))
               (cond
                ((equal actual (nth 3 row))
                 (list name 'current actual actual "Already upgraded"))
                ((and (equal actual (nth 2 row))
                      (or (package-vc-p desc)
                          (and candidate
                               (equal (nth 3 row)
                                      (package-version-join (package-desc-version candidate))))))
                 row)
                (t (list name 'unknown actual nil "Local version or candidate changed; recheck"))))))
         my/package--updates)))

(defun my/package--installed ()
  "Return one active installed descriptor per package, sorted by name."
  (sort (delq nil (mapcar #'cadr package-alist))
        (lambda (a b)
          (string-lessp (symbol-name (package-desc-name a))
                        (symbol-name (package-desc-name b))))))

(defun my/package--git (desc &rest args)
  "Run Git in DESC's checkout and return trimmed output, or signal error."
  (let ((default-directory (file-name-as-directory (package-desc-dir desc)))
        (process-environment (cons "GIT_TERMINAL_PROMPT=0" process-environment)))
    (unless (and (executable-find "git") (executable-find "timeout"))
      (error "Git and timeout are required"))
    (with-temp-buffer
      (unless (eq 0 (apply #'process-file "timeout" nil t nil "45s"
                           "git" args))
        (error "%s: %s" (package-desc-name desc) (string-trim (buffer-string))))
      (string-trim (buffer-string)))))

(defun my/package--short (sha)
  "Shorten a Git SHA."
  (substring sha 0 (min 12 (length sha))))

(defun my/package--version (desc)
  "Return package manager version and, when available, source header."
  (let* ((version (package-version-join (package-desc-version desc)))
         (file (expand-file-name (concat (symbol-name (package-desc-name desc)) ".el")
                                 (package-desc-dir desc)))
         (header (or (and (eq (package-desc-name desc) 'agent-shell)
                          (condition-case nil
                              (progn
                                (require 'agent-shell)
                                (when (fboundp 'agent-shell-version)
                                  (agent-shell-version)))
                            (error nil)))
                     (and (file-readable-p file)
                          (condition-case nil (lm-version file) (error nil))))))
    (if (and header (not (equal header version)))
        (format "%s (%s)" (string-remove-prefix (concat (symbol-name (package-desc-name desc)) " v") header) version)
      version)))

(defun my/package--source (desc)
  "Return source label without guessing installed archive."
  (if (package-vc-p desc) "VC"
    (or (package-desc-archive desc)
        (let ((match (seq-find
                      (lambda (candidate)
                        (equal (package-desc-version desc)
                               (package-desc-version candidate)))
                      (cdr (assq (package-desc-name desc) package-archive-contents)))))
          (when (and match (package-desc-archive match))
            (concat (package-desc-archive match) "*")))
        (let ((candidates (cdr (assq (package-desc-name desc) package-archive-contents))))
          (when (= (length (delete-dups (delq nil (mapcar #'package-desc-archive candidates)))) 1)
            (concat (package-desc-archive (car candidates)) "*")))
        "archive")))

(defun my/package--vc-status (desc)
  "Check Git upstream; return (STATUS CURRENT AVAILABLE DETAIL).
Fetch updates Git metadata only, never the working tree."
  (let* ((head (my/package--git desc "rev-parse" "HEAD"))
         (branch (my/package--git desc "symbolic-ref" "--short" "HEAD"))
         (remote (my/package--git desc "config" "--get"
                                  (concat "branch." branch ".remote")))
         (ref (my/package--git desc "config" "--get"
                               (concat "branch." branch ".merge"))))
    (unless (string-empty-p (my/package--git desc "status" "--porcelain"
                                            "--untracked-files=no"))
      (error "Tracked local changes; update manually"))
    (my/package--git desc "fetch" "--no-tags" "--" remote ref)
    (let* ((tip (my/package--git desc "rev-parse" "FETCH_HEAD"))
           (counts (split-string (my/package--git desc "rev-list" "--left-right"
                                                  "--count" (concat head "..." tip))))
           (ahead (string-to-number (car counts)))
           (behind (string-to-number (cadr counts))))
      (list (cond ((> ahead 0) 'unknown)
                  ((> behind 0) 'update)
                  (t 'current))
            head tip
            (if (> ahead 0) "Local commits; manual review required"
              (format "%s commits behind" behind))))))

(defun my/package--archive-status (desc)
  "Compare installed archive version with the refreshed archive index."
  (let ((available (cadr (assq (package-desc-name desc) package-archive-contents))))
    (list (cond ((not available) 'unknown)
                ((version-list-< (package-desc-version desc)
                                 (package-desc-version available)) 'update)
                (t 'current))
          (package-version-join (package-desc-version desc))
          (and available (package-version-join (package-desc-version available)))
          (if available (or (package-desc-archive available) "archive index")
            "No archive candidate"))))

(defun my/package--report (name lines)
  "Display LINES in a read-only report, dismissible with q."
  (let ((buffer (get-buffer-create name)))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (mapconcat #'identity lines "\n") "\n"))
      (special-mode)
      (setq-local truncate-lines t)
      (goto-char (point-min)))
    (pop-to-buffer buffer '(display-buffer-same-window))))

(defun my/package-list-installed ()
  "Display all installed packages and local versions without network access."
  (interactive)
  (my/package--report
   "*Installed Packages*"
   (append (list "* = archive inferred from index, not recorded at installation" ""
                 (format "%-33s %-12s %s" "Package" "Source" "Installed version / revision"))
         (mapcar
          (lambda (desc)
            (format "%-33s %-12s %s%s"
                    (package-desc-name desc) (my/package--source desc)
                    (my/package--version desc)
                    (if (package-vc-p desc)
                        (condition-case nil
                            (concat "  @" (my/package--short
                                           (my/package--git desc "rev-parse" "HEAD")))
                          (error "  @unknown"))
                      "")))
          (my/package--installed)))))

(defun my/package--show-updates ()
  "Show cached check results, including unknown states."
  (my/package--report
   "*Package Updates*"
   (append
    (list (format "Checked: %s" my/package--checked-at)
          "Archive versions are index/build versions; VC versions are Git revisions."
          "Archive updates are withheld if any configured index did not refresh."
          "" (format "%-33s %-8s %-16s %-16s %s"
                     "Package" "Status" "Installed" "Available" "Detail"))
    (mapcar
     (lambda (entry)
       (pcase-let ((`(,name ,status ,current ,available ,detail) entry))
         (let* ((desc (cadr (assq name package-alist)))
                (vc (and desc (package-vc-p desc)))
                (line (format "%-33s %-8s %-16s %-16s %s"
                              name status
                              (if (and vc current) (my/package--short current) (or current "-"))
                              (if (and vc available) (my/package--short available) (or available "-"))
                              detail)))
           (if (eq status 'update) (propertize line 'face 'success) line))))
     (seq-filter (lambda (entry) (not (eq (cadr entry) 'current)))
                 my/package--updates))
    (list "" (format "%d updates; %d unknown; %d current"
                       (cl-count 'update my/package--updates :key #'cadr)
                       (cl-count 'unknown my/package--updates :key #'cadr)
                       (cl-count 'current my/package--updates :key #'cadr))))))

(defun my/package--archive-times ()
  "Return modification times of configured archive index files."
  (mapcar (lambda (archive)
            (cons (car archive)
                  (let ((attrs (file-attributes
                                (expand-file-name
                                 (concat "archives/" (car archive) "/archive-contents")
                                 package-user-dir))))
                    (and attrs (file-attribute-modification-time attrs)))))
          package-archives))

(defun my/package-refresh ()
  "Refresh archive indexes and Git upstream information, then cache results."
  (interactive)
  (when my/package--busy (user-error "Package maintenance already running"))
  (let ((my/package--busy t)
        (archive-ok t)
        (before (my/package--archive-times))
        (results nil))
    (my/package--cache-clear)
    (condition-case err
        (package-refresh-contents)
      (error (setq archive-ok nil)
             (message "Archive refresh failed: %S" err)))
    ;; Emacs may log archive errors without signaling them. Fail closed.
    (unless (and before
                 (cl-every (lambda (entry)
                             (and (cdr entry)
                                  (not (equal (cdr entry)
                                              (cdr (assoc (car entry) before))))))
                           (my/package--archive-times)))
      (setq archive-ok nil))
    (dolist (desc (my/package--installed))
      (message "Checking %s..." (package-desc-name desc))
      (push (cons (package-desc-name desc)
                  (condition-case err
                      (cond ((package-vc-p desc) (my/package--vc-status desc))
                            (archive-ok (my/package--archive-status desc))
                            (t (list 'unknown nil nil "One or more archive indexes did not refresh; see Messages")))
                    (error (list 'unknown nil nil (error-message-string err)))))
            results))
    (setq my/package--updates (nreverse results)
          my/package--checked-at (format-time-string "%F %T")
          my/package--checked-time (float-time))
    (my/package--cache-save)
    (my/package--show-updates)))

(defun my/package--pending ()
  "Return confirmed updates from the last check."
  (unless (my/package--cache-valid-p)
    (my/package--cache-load))
  (unless (my/package--cache-valid-p)
    (user-error "No fresh update check (24h); run C-c U r"))
  (my/package--reconcile)
  (my/package--cache-save)
  (or (seq-filter (lambda (entry) (eq (cadr entry) 'update))
                  my/package--updates)
      (user-error (if (cl-find 'unknown my/package--updates :key #'cadr)
                      "No confirmed updates; some checks were inconclusive"
                    "No confirmed updates; see check report"))))

(defun my/package--upgrade-archive (desc candidate)
  "Install CANDIDATE before deleting DESC; preserve selection and verify disk."
  (let* ((name (package-desc-name desc))
         (wanted (package-desc-version candidate))
         (package-install-upgrade-built-in t)
         (installed nil))
    (unless (and (eq name (package-desc-name candidate))
                 (not (package-vc-p desc))
                 (version-list-<= (package-desc-version desc) wanted))
      (error "Invalid archive upgrade candidate for %s" name))
    (when (version-list-< (package-desc-version desc) wanted)
      ;; A descriptor requests the exact archive version, not merely a name
      ;; that package.el could resolve to an already installed built-in.
      (package-install candidate 'dont-select))
    (setq installed (seq-find
                     (lambda (item)
                       (and (package-desc-p item)
                            (equal wanted (package-desc-version item))
                            (not (package-vc-p item))
                            (stringp (package-desc-dir item))
                            (file-directory-p (package-desc-dir item))))
                     (cdr (assq name package-alist))))
    (unless installed
      (error "Expected archive version not installed: %s %s"
             name (package-version-join wanted)))
    (when (and (version-list-< (package-desc-version desc) wanted)
               (memq desc (cdr (assq name package-alist))))
      (unless (and (stringp (package-desc-dir desc))
                   (not (file-equal-p (package-desc-dir desc)
                                      (package-desc-dir installed))))
        (error "Unsafe old package directory: %s" name))
      (package-delete desc 'force 'dont-unselect))
    installed))

(defun my/package--apply (entries)
  "Upgrade ENTRIES sequentially with one snapshot and stop on error."
  (when my/package--busy (user-error "Package maintenance already running"))
  (let ((my/package--busy t)
        (backup (my/package-backup))
        (process-environment (cons "GIT_CONFIG_COUNT=1"
                                   (cons "GIT_CONFIG_KEY_0=pull.ff"
                                         (cons "GIT_CONFIG_VALUE_0=only"
                                               process-environment)))))
    ;; Remove persistent cache during mutation; only save after success.
    (when (file-exists-p my/package-cache-file)
      (delete-file my/package-cache-file))
    (unwind-protect
        (progn
          (dolist (entry entries)
      (pcase-let ((`(,name ,_status ,current ,available ,_detail) entry))
        (let ((desc (cadr (assq name package-alist))))
          (unless desc (error "Package disappeared: %s" name))
          (my/package--log (format "START %s backup=%s" name backup))
          (condition-case err
              (progn
                (if (package-vc-p desc)
                    (progn
                      (unless (and (equal current (my/package--git desc "rev-parse" "HEAD"))
                                   (string-empty-p (my/package--git desc "status" "--porcelain"
                                                                    "--untracked-files=no")))
                        (error "Checkout changed; recheck %s" name))
                      (let ((proc (package-upgrade name)))
                        (unless (processp proc)
                          (error "No Git upgrade process for %s" name))
                        (while (process-live-p proc) (accept-process-output proc 0.2))
                        (unless (and (eq (process-status proc) 'exit)
                                     (zerop (process-exit-status proc)))
                          (error "Git upgrade failed for %s" name)))
                      (unless (equal available (my/package--git desc "rev-parse" "HEAD"))
                        (error "Remote revision changed; recheck %s" name)))
                  (let ((candidate (cadr (assq name package-archive-contents))))
                    (unless (and candidate
                                 (equal available (package-version-join
                                                   (package-desc-version candidate))))
                      (error "Archive candidate changed; recheck %s" name))
                    (unless (or (equal current (my/package--local-revision desc))
                                (equal available (my/package--local-revision desc)))
                      (error "Installed version changed; recheck %s" name))
                    (my/package--upgrade-archive desc candidate)))
                (my/package--log (format "RETURN %s; verify activation" name)))
            (error
             (my/package--log (format "ERROR %s %S" name err))
             (signal (car err) (cdr err)))))))
          (my/package--reconcile)
          (my/package--cache-save))
      (unless (file-exists-p my/package-cache-file)
        (my/package--cache-clear)))
    (message "Upgrade commands finished; inspect Messages, run c, then restart")))

(defun my/package-upgrade ()
  "Upgrade one confirmed outdated package after a snapshot."
  (interactive)
  (let* ((choices (mapcar
                   (lambda (entry)
                     (cons (let* ((name (car entry))
                                   (desc (cadr (assq name package-alist)))
                                   (vc (and desc (package-vc-p desc))))
                              (format "%-33s %-16s -> %-16s [%s]"
                                      name
                                      (if vc (my/package--short (nth 2 entry)) (nth 2 entry))
                                      (if vc (my/package--short (nth 3 entry)) (nth 3 entry))
                                      (if vc "VC" "archive"))) entry))
                   (my/package--pending)))
         (entry (cdr (assoc (completing-read "Upgrade outdated package: "
                                             choices nil t) choices))))
    (when (and entry (yes-or-no-p (format "Back up and upgrade %s? " (car entry))))
      (my/package--apply (list entry)))))

(defun my/package-upgrade-all ()
  "Upgrade all confirmed outdated packages with a single snapshot."
  (interactive)
  (let ((entries (my/package--pending)))
    (when (yes-or-no-p (format "Back up and upgrade %d packages (%s)? "
                              (length entries)
                              (mapconcat (lambda (e) (symbol-name (car e))) entries ", ")))
      (my/package--apply entries))))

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
      (pop-to-buffer buffer '(display-buffer-same-window))
      (unless (eq status 0)
        (user-error "Package smoke check failed; see *Package Check*")))))

(transient-define-prefix my/package-menu ()
  "Maintain installed packages without replacing package.el."
  [["Packages"
    ("l" "List installed packages" my/package-list-installed)
    ("r" "Check for updates" my/package-refresh)
    ("u" "Upgrade selected package" my/package-upgrade)
    ("U" "Upgrade all confirmed updates" my/package-upgrade-all)]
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

(my/package--cache-load)

(provide 'init-packages)
;;; init-packages.el ends here
