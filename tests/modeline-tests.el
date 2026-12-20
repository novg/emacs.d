;;; modeline-tests.el --- Modeline startup tests -*- lexical-binding: t; -*-

(require 'ert)
(require 'cl-lib)
(require 'use-package)
(require 'init-modeline)

(ert-deftest my/modeline-headless-start-keeps-icons-height-and-one-git-timer ()
  (let ((config (file-name-directory (locate-library "init-modeline"))))
    (with-temp-buffer
      (let ((status
             (call-process
              (expand-file-name invocation-name invocation-directory)
              nil t nil "-Q" "--batch" "-L" config "--eval"
              (prin1-to-string
               '(progn
                  (require 'package)
                  (package-initialize)
                  (require 'use-package)
                  (require 'cl-lib)
                  (require 'ert)
                  (should-not (display-graphic-p))
                  (require 'init-modeline)
                  (should doom-modeline-icon)
                  (should (= doom-modeline-height 22))
                  (let ((timer my/modeline-git-branch-timer))
                    (load "init-modeline" nil t)
                    (should (eq timer my/modeline-git-branch-timer))
                    (should
                     (= 1 (cl-count #'my/modeline-refresh-git-branches timer-list
                                    :key #'timer--function)))))))))
        (unless (equal status 0)
          (ert-fail (buffer-string)))))))

(defmacro my/with-modeline-frames (frames selected &rest body)
  "Model distinct terminals, each with a buffer named by its frame symbol."
  (declare (indent 2))
  `(let* ((native-comp-enable-subr-trampolines nil)
          (layout ,frames)
          (active ,selected)
          (buffers (mapcar (lambda (frame)
                             (cons frame (generate-new-buffer " *modeline*")))
                           layout)))
     (unwind-protect
         (cl-letf (((symbol-function 'frame-list) (lambda () layout))
                   ((symbol-function 'frame-visible-p)
                    (lambda (frame) (pcase frame ('hidden nil) ('minimized 'icon) (_ t))))
                   ((symbol-function 'frame-parent) (lambda (frame) (eq frame 'child)))
                   ((symbol-function 'terminal-name)
                    (lambda (frame) (if (eq frame 'service) "initial_terminal" (symbol-name frame))))
                   ((symbol-function 'window-list)
                    (lambda (frame minibuf)
                      (should (eq minibuf 'no-minibuf))
                      (list frame)))
                   ;; Emacs 30.1 limits 'visible to the selected terminal.
                   ((symbol-function 'window-list-1)
                    (lambda (_window _minibuf scope)
                      (if (eq scope 'visible) (list active) layout)))
                   ((symbol-function 'window-buffer)
                    (lambda (window) (alist-get window buffers)))
                   ((symbol-function 'locate-dominating-file)
                    (lambda (directory _name) directory))
                   ((symbol-function 'my/modeline-read-git-branch)
                    (lambda (_) "main")))
           ,@body)
       (mapc (lambda (entry) (kill-buffer (cdr entry))) buffers))))

(ert-deftest my/modeline-refreshes-all-user-terminals ()
  (my/with-modeline-frames '(gui tty-a tty-b) 'gui
    (dolist (selected layout)
      (setq active selected)
      (dolist (entry buffers)
        (with-current-buffer (cdr entry) (setq my/modeline-git-branch "old")))
      (my/modeline-refresh-git-branches)
      (dolist (entry buffers)
        (should (equal "main" (buffer-local-value 'my/modeline-git-branch (cdr entry))))))))

(ert-deftest my/modeline-excludes-service-and-child-frames ()
  (my/with-modeline-frames '(service child hidden minimized F1) 'service
    (my/modeline-refresh-git-branches)
    (dolist (entry buffers)
      (should (equal (buffer-local-value 'my/modeline-git-branch (cdr entry))
                     (and (memq (car entry) '(minimized F1)) "main"))))
    (setq layout '(service))
    (cl-letf (((symbol-function 'my/modeline-read-git-branch)
               (lambda (_) (ert-fail "Git called without user frames"))))
      (my/modeline-refresh-git-branches))))

(ert-deftest my/modeline-reads-each-repository-once ()
  (my/with-modeline-frames '(gui tty other remote) 'gui
    (let (reads)
      (dolist (entry buffers)
        (with-current-buffer (cdr entry)
          (setq default-directory (pcase (car entry)
                                    ('other "/second/")
                                    ('remote "/ssh:example.invalid:/repo/")
                                    (_ "/first/")))))
      (cl-letf (((symbol-function 'window-list)
                 (lambda (frame _minibuf) (if (eq frame 'gui) '(gui gui) (list frame))))
                ((symbol-function 'my/modeline-read-git-branch)
                 (lambda (root) (push root reads) root)))
        (my/modeline-refresh-git-branches)
        (should (equal (sort reads #'string<) '("/first/" "/second/")))
        (should (equal (buffer-local-value 'my/modeline-git-branch (alist-get 'tty buffers))
                       "/first/"))))))

(ert-deftest my/modeline-refresh-preserves-selection ()
  (save-window-excursion
    (let ((frame (selected-frame))
          (window (selected-window)))
      (split-window-right)
      (with-temp-buffer
        (let ((buffer (current-buffer)))
          (cl-letf (((symbol-function 'terminal-name) (lambda (&rest _) "/dev/pts/1")))
            (my/modeline-refresh-git-branches))
          (should (eq (selected-frame) frame))
          (should (eq (selected-window) window))
          (should (eq (current-buffer) buffer)))))))

(provide 'modeline-tests)
;;; modeline-tests.el ends here
