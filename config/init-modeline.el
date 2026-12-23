;;; init-modeline.el --- modeline configuration -*- lexical-binding: t; -*-

(require 'seq)

;; Display repository branches even in buffers without a visited file.
(defvar-local my/modeline-git-branch nil)
(defvar my/modeline-git-branch-timer nil)

(defun my/modeline-read-git-branch (directory)
  "Return the current Git branch or detached HEAD identifier in DIRECTORY."
  (when (and directory (not (file-remote-p directory))
             (file-directory-p directory) (executable-find "git"))
    (with-temp-buffer
      (let ((default-directory directory))
        (cond
         ((eq 0 (process-file "git" nil t nil
                              "symbolic-ref" "--quiet" "--short" "HEAD"))
          (string-trim (buffer-string)))
         (t
          (erase-buffer)
          (when (eq 0 (process-file "git" nil t nil
                                    "rev-parse" "--short" "HEAD"))
            (concat "HEAD@" (string-trim (buffer-string))))))))))

(defun my/modeline-user-windows ()
  "Return non-minibuffer windows of visible or minimized user frames.
Enumerate frames explicitly because `window-list-1' with `visible'
only considers the selected terminal in Emacs 30.1."
  (seq-mapcat
   (lambda (frame)
     (when (and (frame-visible-p frame)
                (not (frame-parent frame))
                (not (equal (terminal-name frame) "initial_terminal")))
       (window-list frame 'no-minibuf)))
   (frame-list)))

(defun my/modeline-vc-branch-current-p (branch)
  "Return non-nil if Git VC already displays BRANCH."
  (let ((name (doom-modeline-vcs-name)))
    (or (equal branch name)
        ;; Emacs 30 shows seven hex digits, Git uses core.abbrev.
        (and (string-match-p "\\`HEAD@[[:xdigit:]]+\\'" branch)
             name (string-match-p "\\`[[:xdigit:]]\\{7\\}\\'" name)
             (or (string-prefix-p name (substring branch 5))
                 (string-prefix-p (substring branch 5) name))))))

(defun my/modeline-refresh-git-branches (&rest _)
  "Refresh Git branches on visible and minimized user frames across terminals."
  (let ((cache (make-hash-table :test #'equal)))
    (dolist (window (my/modeline-user-windows))
      (with-current-buffer (window-buffer window)
        (let* ((directory default-directory)
               (root (and directory (not (file-remote-p directory))
                          (locate-dominating-file directory ".git")))
               (branch (when root
                         (let ((cached (gethash root cache 'missing)))
                           (if (eq cached 'missing)
                               (puthash root (my/modeline-read-git-branch root) cache)
                             cached)))))
          (unless (equal branch my/modeline-git-branch)
            ;; Commit the cache only after VC succeeds, so a failed
            ;; buffer is retried on the next pass.
            (let ((old-mode vc-mode))
              (condition-case err
                  (progn
                    (when (and branch buffer-file-name vc-mode
                               (not (file-remote-p buffer-file-name))
                               (eq (vc-backend buffer-file-name) 'Git)
                               (not (my/modeline-vc-branch-current-p branch)))
                      (vc-refresh-state))
                    (setq my/modeline-git-branch branch)
                    (force-mode-line-update))
                (error
                 ;; vc-refresh-state clears vc-mode before probing Git.
                 (setq vc-mode old-mode)
                 (message "Modeline VC (%s): %s" (buffer-name)
                          (error-message-string err)))))))))))

(defun my/modeline-git-branch-display ()
  "Provide a branch when the standard Doom VCS segment is unavailable."
  (when (and my/modeline-git-branch
             (or (derived-mode-p 'magit-mode)
                 (not (and buffer-file-name
                           (bound-and-true-p doom-modeline--vcs)))))
    (concat " "
            (if (and (display-graphic-p) (fboundp 'nerd-icons-devicon))
                (nerd-icons-devicon "nf-dev-git_branch" :face 'doom-modeline-info)
              "Git:")
            " "
            (propertize my/modeline-git-branch 'face 'doom-modeline-vcs-default)
            " ")))

(use-package doom-modeline
  :ensure t
  :demand t
  :custom
  (doom-modeline-height 22)
  (doom-modeline-vcs-max-length 50)
  :config
  ;; Use a dedicated segment rather than global-mode-string, which may
  ;; be suppressed by Doom's misc-info formatting.
  (doom-modeline-def-segment my/git-branch
    (my/modeline-git-branch-display))
  (doom-modeline-def-modeline 'main
    '(eldoc bar window-state workspace-name window-number modals matches follow
      buffer-info remote-host buffer-position word-count parrot selection-info)
    '(compilation objed-state misc-info project-name persp-name battery grip
      irc mu4e gnus github debug repl lsp spell minor-modes input-method
      indent-info buffer-encoding major-mode process vcs my/git-branch check time))
  (doom-modeline-def-modeline 'vcs
    '(bar window-state window-number modals matches buffer-info remote-host
      buffer-position parrot selection-info)
    '(compilation misc-info battery irc mu4e gnus github debug minor-modes
      buffer-encoding major-mode process my/git-branch time))
  (doom-modeline-mode 1)
  ;; Refresh on window/buffer changes, without waiting for the timer.
  (add-hook 'window-buffer-change-functions
            #'my/modeline-refresh-git-branches)
  (add-hook 'window-selection-change-functions
            #'my/modeline-refresh-git-branches)
  (with-eval-after-load 'magit
    (add-hook 'magit-post-refresh-hook
              #'my/modeline-refresh-git-branches))
  (my/modeline-refresh-git-branches)
  ;; Keep polling for Git operations performed outside Emacs.
  (unless (timerp my/modeline-git-branch-timer)
    (setq my/modeline-git-branch-timer
          (run-with-timer 0 3 #'my/modeline-refresh-git-branches))))

(provide 'init-modeline)
;;; init-modeline.el ends here
